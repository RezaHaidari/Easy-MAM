#include "cloud_fuse.h"

#include <cstring>
#include <string>

namespace {
FlMethodChannel* g_channel = nullptr;
}  // namespace

#ifdef HAVE_FUSE3

#define FUSE_USE_VERSION 31
#include <fuse.h>

#include <errno.h>
#include <fcntl.h>
#include <stdlib.h>
#include <sys/stat.h>
#include <sys/statvfs.h>
#include <unistd.h>

#include <chrono>
#include <condition_variable>
#include <cstring>
#include <map>
#include <memory>
#include <mutex>
#include <set>
#include <thread>
#include <vector>

namespace {

// ---- asking the Dart side ---------------------------------------------------------------------

struct Call {
  std::string method;
  FlValue* args = nullptr;
  std::mutex mutex;
  std::condition_variable cv;
  bool done = false;
  FlValue* result = nullptr;
  std::string error;
  int64_t status = 0;  // the cloud's HTTP status of a failure (0: no answer)
};

std::mutex g_calls_mutex;
std::set<std::shared_ptr<Call>> g_calls;  // waiting for an answer
bool g_shutting_down = false;

void Finish(const std::shared_ptr<Call>& call, FlValue* result, const std::string& error, int64_t status) {
  {
    std::lock_guard<std::mutex> lock(call->mutex);
    if (call->done) {
      if (result) fl_value_unref(result);
      return;
    }
    call->result = result;
    call->error = error;
    call->status = status;
    call->done = true;
  }
  call->cv.notify_all();
}

void OnResponse(GObject* object, GAsyncResult* result, gpointer data) {
  auto* boxed = static_cast<std::shared_ptr<Call>*>(data);
  std::shared_ptr<Call> call = *boxed;
  delete boxed;
  g_autoptr(GError) error = nullptr;
  g_autoptr(FlMethodResponse) response = fl_method_channel_invoke_method_finish(FL_METHOD_CHANNEL(object), result, &error);
  if (response && FL_IS_METHOD_SUCCESS_RESPONSE(response)) {
    FlValue* value = fl_method_success_response_get_result(FL_METHOD_SUCCESS_RESPONSE(response));
    Finish(call, value ? fl_value_ref(value) : nullptr, "", 0);
    return;
  }
  int64_t status = 0;
  std::string message = error ? error->message : "Easy MAM did not answer.";
  if (response && FL_IS_METHOD_ERROR_RESPONSE(response)) {
    auto* failure = FL_METHOD_ERROR_RESPONSE(response);
    const gchar* text = fl_method_error_response_get_message(failure);
    if (text) message = text;
    FlValue* details = fl_method_error_response_get_details(failure);
    if (details && fl_value_get_type(details) == FL_VALUE_TYPE_INT) status = fl_value_get_int(details);
  }
  Finish(call, nullptr, message, status);
}

gboolean InvokeOnMain(gpointer data) {
  auto* boxed = static_cast<std::shared_ptr<Call>*>(data);
  std::shared_ptr<Call> call = *boxed;
  if (!g_channel) {
    delete boxed;
    Finish(call, nullptr, "Easy MAM is not running.", 0);
    return G_SOURCE_REMOVE;
  }
  fl_method_channel_invoke_method(g_channel, call->method.c_str(), call->args, nullptr, OnResponse, boxed);
  return G_SOURCE_REMOVE;
}

// Asks the Dart side (from a FUSE thread; the channel lives on the main loop) and waits.
// The result is the caller's to unref; null with [status] set (an errno) on failure.
FlValue* Ask(const char* method, FlValue* args, int* error) {
  auto call = std::make_shared<Call>();
  call->method = method;
  call->args = args;
  {
    std::lock_guard<std::mutex> lock(g_calls_mutex);
    if (g_shutting_down) {
      fl_value_unref(args);
      *error = EIO;
      return nullptr;
    }
    g_calls.insert(call);
  }
  g_main_context_invoke(nullptr, InvokeOnMain, new std::shared_ptr<Call>(call));
  {
    std::unique_lock<std::mutex> lock(call->mutex);
    call->cv.wait(lock, [&] { return call->done; });
  }
  {
    std::lock_guard<std::mutex> lock(g_calls_mutex);
    g_calls.erase(call);
  }
  fl_value_unref(args);
  if (!call->result && !call->error.empty()) {
    // The cloud's answer as an errno: gone, not allowed, or out of reach.
    *error = call->status == 404 ? ENOENT : call->status == 401 || call->status == 403 ? EACCES : EIO;
    g_warning("Easy MAM: %s failed: %s", method, call->error.c_str());
    return nullptr;
  }
  *error = 0;
  return call->result ? call->result : fl_value_new_null();
}

FlValue* PathArgs(const std::string& path) {
  FlValue* args = fl_value_new_map();
  fl_value_set_string_take(args, "path", fl_value_new_string(path.c_str()));
  return args;
}

// ---- what the drive knows -------------------------------------------------------------------

struct Entry {
  std::string name;
  bool folder = false;
  int64_t size = 0;
  int64_t modified = 0;  // ms since the epoch
};

struct Listing {
  std::chrono::steady_clock::time_point at;
  std::vector<Entry> entries;
};

// An open file: a cached download (reading) or a local copy being written.
struct Handle {
  int fd = -1;
  std::string staging;  // the local copy being written (empty when reading)
  bool dirty = false;
  bool fresh = false;  // made here, not in the cloud yet
};

std::mutex g_mutex;
std::map<std::string, Listing> g_listings;  // folder → what it holds
std::map<std::string, std::string> g_local;  // made here, not in the cloud (yet): path → copy
std::string g_root;
std::string g_staging_dir;
struct fuse* g_fuse = nullptr;
std::thread g_loop;
constexpr auto kListingLifetime = std::chrono::seconds(10);

// `/Projects/a.mp4` → `Projects/a.mp4`.
std::string Rel(const char* path) {
  std::string p = path ? path : "";
  while (!p.empty() && p.front() == '/') p.erase(0, 1);
  return p;
}

std::string Parent(const std::string& rel) {
  auto i = rel.find_last_of('/');
  return i == std::string::npos ? std::string() : rel.substr(0, i);
}

std::string Name(const std::string& rel) {
  auto i = rel.find_last_of('/');
  return i == std::string::npos ? rel : rel.substr(i + 1);
}

// Editors' and file managers' own files (atomic saves, locks, swap files): kept here, and
// sent to the cloud only when renamed to a real name.
bool LocalOnly(const std::string& rel) {
  auto name = Name(rel);
  auto ends = [&](const char* suffix) {
    size_t n = strlen(suffix);
    return name.size() >= n && name.compare(name.size() - n, n, suffix) == 0;
  };
  return name.empty() || name[0] == '.' || name[0] == '~' || ends("~") || ends(".swp") || ends(".swx") ||
         ends(".tmp");
}

void Forget(const std::string& folder) {
  std::lock_guard<std::mutex> lock(g_mutex);
  for (auto it = g_listings.begin(); it != g_listings.end();) {
    if (it->first == folder || (folder.empty() ? true : it->first.rfind(folder + "/", 0) == 0)) {
      it = g_listings.erase(it);
    } else {
      ++it;
    }
  }
}

// What [folder] holds (from the cloud, kept for a few seconds).
int List(const std::string& folder, std::vector<Entry>* out) {
  {
    std::lock_guard<std::mutex> lock(g_mutex);
    auto it = g_listings.find(folder);
    if (it != g_listings.end() && std::chrono::steady_clock::now() - it->second.at < kListingLifetime) {
      *out = it->second.entries;
      return 0;
    }
  }
  int error = 0;
  FlValue* result = Ask("list", PathArgs(folder), &error);
  if (!result) return -error;
  std::vector<Entry> entries;
  if (fl_value_get_type(result) == FL_VALUE_TYPE_LIST) {
    for (size_t i = 0; i < fl_value_get_length(result); ++i) {
      FlValue* e = fl_value_get_list_value(result, i);
      if (fl_value_get_type(e) != FL_VALUE_TYPE_MAP) continue;
      Entry entry;
      FlValue* v;
      if ((v = fl_value_lookup_string(e, "name")) && fl_value_get_type(v) == FL_VALUE_TYPE_STRING)
        entry.name = fl_value_get_string(v);
      if ((v = fl_value_lookup_string(e, "folder")) && fl_value_get_type(v) == FL_VALUE_TYPE_BOOL)
        entry.folder = fl_value_get_bool(v);
      if ((v = fl_value_lookup_string(e, "size")) && fl_value_get_type(v) == FL_VALUE_TYPE_INT)
        entry.size = fl_value_get_int(v);
      if ((v = fl_value_lookup_string(e, "modified")) && fl_value_get_type(v) == FL_VALUE_TYPE_INT)
        entry.modified = fl_value_get_int(v);
      if (!entry.name.empty()) entries.push_back(entry);
    }
  }
  fl_value_unref(result);
  std::lock_guard<std::mutex> lock(g_mutex);
  g_listings[folder] = {std::chrono::steady_clock::now(), entries};
  *out = entries;
  return 0;
}

int Find(const std::string& rel, Entry* out) {
  std::vector<Entry> entries;
  int error = List(Parent(rel), &entries);
  if (error) return error;
  for (const auto& e : entries) {
    if (e.name == Name(rel)) {
      *out = e;
      return 0;
    }
  }
  return -ENOENT;
}

std::string LocalCopy(const std::string& rel) {
  std::lock_guard<std::mutex> lock(g_mutex);
  auto it = g_local.find(rel);
  return it == g_local.end() ? std::string() : it->second;
}

// A new empty local file for writing; its path.
std::string NewStaging() {
  std::string pattern = g_staging_dir + "/upload-XXXXXX";
  std::vector<char> buffer(pattern.begin(), pattern.end());
  buffer.push_back('\0');
  int fd = mkstemp(buffer.data());
  if (fd < 0) return std::string();
  close(fd);
  return std::string(buffer.data());
}

bool CopyFile(const std::string& from, const std::string& to) {
  int in = open(from.c_str(), O_RDONLY);
  if (in < 0) return false;
  int out = open(to.c_str(), O_WRONLY | O_TRUNC);
  if (out < 0) {
    close(in);
    return false;
  }
  std::vector<char> buffer(1 << 20);
  ssize_t n;
  bool ok = true;
  while ((n = read(in, buffer.data(), buffer.size())) > 0) {
    if (write(out, buffer.data(), static_cast<size_t>(n)) != n) {
      ok = false;
      break;
    }
  }
  close(in);
  close(out);
  return ok && n == 0;
}

// The downloaded copy of [rel] (null-terminated path), or an errno.
int Fetch(const std::string& rel, std::string* local) {
  int error = 0;
  FlValue* result = Ask("fetch", PathArgs(rel), &error);
  if (!result) return -error;
  if (fl_value_get_type(result) == FL_VALUE_TYPE_STRING) *local = fl_value_get_string(result);
  fl_value_unref(result);
  return local->empty() ? -EIO : 0;
}

// Sends the copy at [file] to the cloud as [rel] (new, or a new version of what is there).
int Upload(const std::string& rel, const std::string& file, bool exists) {
  FlValue* args = PathArgs(rel);
  fl_value_set_string_take(args, "file", fl_value_new_string(file.c_str()));
  if (!exists) fl_value_set_string_take(args, "folder", fl_value_new_bool(false));
  int error = 0;
  FlValue* result = Ask(exists ? "replace" : "create", args, &error);
  if (!result) return -error;
  fl_value_unref(result);
  Forget(Parent(rel));
  return 0;
}

int Simple(const char* method, FlValue* args) {
  int error = 0;
  FlValue* result = Ask(method, args, &error);
  if (!result) return -error;
  fl_value_unref(result);
  return 0;
}

// ---- the file system ------------------------------------------------------------------------

void* OnInit(struct fuse_conn_info*, struct fuse_config* config) {
  config->attr_timeout = 2;
  config->entry_timeout = 2;
  config->negative_timeout = 0;
  config->hard_remove = 1;
  return nullptr;
}

void FillStat(struct stat* st, bool folder, int64_t size, int64_t modified) {
  memset(st, 0, sizeof(*st));
  st->st_mode = folder ? (S_IFDIR | 0755) : (S_IFREG | 0644);
  st->st_nlink = folder ? 2 : 1;
  st->st_size = folder ? 0 : size;
  st->st_uid = getuid();
  st->st_gid = getgid();
  time_t t = modified > 0 ? static_cast<time_t>(modified / 1000) : time(nullptr);
  st->st_mtime = st->st_ctime = st->st_atime = t;
  st->st_blocks = (st->st_size + 511) / 512;
}

int OnGetattr(const char* path, struct stat* st, struct fuse_file_info*) {
  auto rel = Rel(path);
  if (rel.empty()) {
    FillStat(st, true, 0, 0);
    return 0;
  }
  auto local = LocalCopy(rel);
  if (!local.empty()) {
    struct stat ls;
    if (stat(local.c_str(), &ls) != 0) return -errno;
    FillStat(st, false, ls.st_size, static_cast<int64_t>(ls.st_mtime) * 1000);
    return 0;
  }
  Entry entry;
  int error = Find(rel, &entry);
  if (error) return error;
  FillStat(st, entry.folder, entry.size, entry.modified);
  return 0;
}

int OnReaddir(const char* path, void* buffer, fuse_fill_dir_t fill, off_t, struct fuse_file_info*,
              enum fuse_readdir_flags) {
  auto rel = Rel(path);
  std::vector<Entry> entries;
  int error = List(rel, &entries);
  if (error) return error;
  fill(buffer, ".", nullptr, 0, static_cast<fuse_fill_dir_flags>(0));
  fill(buffer, "..", nullptr, 0, static_cast<fuse_fill_dir_flags>(0));
  std::set<std::string> names;
  for (const auto& e : entries) {
    names.insert(e.name);
    fill(buffer, e.name.c_str(), nullptr, 0, static_cast<fuse_fill_dir_flags>(0));
  }
  std::lock_guard<std::mutex> lock(g_mutex);
  for (const auto& local : g_local) {
    const auto& p = local.first;
    if (Parent(p) == rel && !names.count(Name(p))) {
      fill(buffer, Name(p).c_str(), nullptr, 0, static_cast<fuse_fill_dir_flags>(0));
    }
  }
  return 0;
}

int OnMkdir(const char* path, mode_t) {
  auto rel = Rel(path);
  FlValue* args = PathArgs(rel);
  fl_value_set_string_take(args, "folder", fl_value_new_bool(true));
  int error = Simple("create", args);
  Forget(Parent(rel));
  return error;
}

int OnUnlink(const char* path) {
  auto rel = Rel(path);
  auto local = LocalCopy(rel);
  if (!local.empty()) {
    unlink(local.c_str());
    std::lock_guard<std::mutex> lock(g_mutex);
    g_local.erase(rel);
    return 0;
  }
  int error = Simple("delete", PathArgs(rel));
  Forget(Parent(rel));
  return error;
}

int OnRmdir(const char* path) {
  auto rel = Rel(path);
  int error = Simple("delete", PathArgs(rel));
  Forget(Parent(rel));
  Forget(rel);
  return error;
}

int OnRename(const char* from_path, const char* to_path, unsigned int) {
  auto from = Rel(from_path), to = Rel(to_path);
  auto local = LocalCopy(from);
  if (!local.empty()) {
    {
      std::lock_guard<std::mutex> lock(g_mutex);
      g_local.erase(from);
      if (LocalOnly(to)) {
        g_local[to] = local;
        return 0;
      }
    }
    // A save finished (written to a temporary name, then renamed onto the real one).
    Entry existing;
    bool exists = Find(to, &existing) == 0;
    int error = Upload(to, local, exists);
    unlink(local.c_str());
    return error;
  }
  Entry target;
  if (Find(to, &target) == 0) {
    int error = Simple("delete", PathArgs(to));  // replaced, as rename does
    if (error) return error;
  }
  FlValue* args = PathArgs(from);
  fl_value_set_string_take(args, "to", fl_value_new_string(to.c_str()));
  int error = Simple("rename", args);
  Forget(Parent(from));
  Forget(Parent(to));
  Forget(from);
  return error;
}

int OnCreate(const char* path, mode_t, struct fuse_file_info* fi) {
  auto rel = Rel(path);
  auto staging = NewStaging();
  if (staging.empty()) return -EIO;
  int fd = open(staging.c_str(), O_RDWR);
  if (fd < 0) return -errno;
  {
    std::lock_guard<std::mutex> lock(g_mutex);
    g_local[rel] = staging;
  }
  auto* handle = new Handle{fd, staging, true, true};
  fi->fh = reinterpret_cast<uint64_t>(handle);
  return 0;
}

int OnOpen(const char* path, struct fuse_file_info* fi) {
  auto rel = Rel(path);
  auto local = LocalCopy(rel);
  if (!local.empty()) {
    int fd = open(local.c_str(), fi->flags & ~(O_CREAT | O_EXCL));
    if (fd < 0) return -errno;
    fi->fh = reinterpret_cast<uint64_t>(new Handle{fd, local, false, true});
    return 0;
  }
  bool writing = (fi->flags & O_ACCMODE) != O_RDONLY;
  bool truncating = (fi->flags & O_TRUNC) != 0;
  std::string cached;
  if (!writing || !truncating) {
    int error = Fetch(rel, &cached);
    if (error) return error;
  }
  if (!writing) {
    int fd = open(cached.c_str(), O_RDONLY);
    if (fd < 0) return -errno;
    fi->fh = reinterpret_cast<uint64_t>(new Handle{fd, std::string(), false, false});
    return 0;
  }
  // Written here: a local copy, sent to the cloud when closed.
  auto staging = NewStaging();
  if (staging.empty() || (!truncating && !CopyFile(cached, staging))) return -EIO;
  int fd = open(staging.c_str(), O_RDWR);
  if (fd < 0) return -errno;
  fi->fh = reinterpret_cast<uint64_t>(new Handle{fd, staging, truncating, false});
  return 0;
}

int OnRead(const char*, char* buffer, size_t size, off_t offset, struct fuse_file_info* fi) {
  auto* handle = reinterpret_cast<Handle*>(fi->fh);
  ssize_t n = pread(handle->fd, buffer, size, offset);
  return n < 0 ? -errno : static_cast<int>(n);
}

int OnWrite(const char*, const char* buffer, size_t size, off_t offset, struct fuse_file_info* fi) {
  auto* handle = reinterpret_cast<Handle*>(fi->fh);
  if (handle->staging.empty()) return -EBADF;
  ssize_t n = pwrite(handle->fd, buffer, size, offset);
  if (n < 0) return -errno;
  handle->dirty = true;
  return static_cast<int>(n);
}

int OnTruncate(const char* path, off_t size, struct fuse_file_info* fi) {
  if (fi && fi->fh) {
    auto* handle = reinterpret_cast<Handle*>(fi->fh);
    if (handle->staging.empty()) return -EBADF;
    handle->dirty = true;
    return ftruncate(handle->fd, size) == 0 ? 0 : -errno;
  }
  auto rel = Rel(path);
  auto local = LocalCopy(rel);
  if (!local.empty()) return truncate(local.c_str(), size) == 0 ? 0 : -errno;
  // Truncated without being opened: a new version from the downloaded copy.
  std::string cached;
  int error = Fetch(rel, &cached);
  if (error) return error;
  auto staging = NewStaging();
  if (staging.empty() || !CopyFile(cached, staging) || truncate(staging.c_str(), size) != 0) return -EIO;
  error = Upload(rel, staging, true);
  unlink(staging.c_str());
  return error;
}

int OnRelease(const char* path, struct fuse_file_info* fi) {
  auto* handle = reinterpret_cast<Handle*>(fi->fh);
  if (!handle) return 0;
  close(handle->fd);
  auto rel = Rel(path);
  int error = 0;
  if (handle->fresh) {
    // Made here: to the cloud now (unless it is an editor's own file, or it was renamed
    // and sent already).
    if (!LocalOnly(rel) && LocalCopy(rel) == handle->staging) {
      error = Upload(rel, handle->staging, false);
      if (!error) {
        std::lock_guard<std::mutex> lock(g_mutex);
        g_local.erase(rel);
      }
      if (!error) unlink(handle->staging.c_str());
    }
  } else if (!handle->staging.empty()) {
    if (handle->dirty) error = Upload(rel, handle->staging, true);
    unlink(handle->staging.c_str());
  }
  delete handle;
  return error;
}

int OnStatfs(const char*, struct statvfs* st) {
  memset(st, 0, sizeof(*st));
  st->f_bsize = st->f_frsize = 4096;
  st->f_blocks = st->f_bfree = st->f_bavail = 1ULL << 32;  // 16 TB: the cloud's room is not known here
  st->f_files = st->f_ffree = 1 << 24;
  st->f_namemax = 255;
  return 0;
}

int OnChmod(const char*, mode_t, struct fuse_file_info*) { return 0; }
int OnChown(const char*, uid_t, gid_t, struct fuse_file_info*) { return 0; }
int OnUtimens(const char*, const struct timespec*, struct fuse_file_info*) { return 0; }

struct fuse_operations Operations() {
  struct fuse_operations ops;
  memset(&ops, 0, sizeof(ops));
  ops.init = OnInit;
  ops.getattr = OnGetattr;
  ops.readdir = OnReaddir;
  ops.mkdir = OnMkdir;
  ops.unlink = OnUnlink;
  ops.rmdir = OnRmdir;
  ops.rename = OnRename;
  ops.create = OnCreate;
  ops.open = OnOpen;
  ops.read = OnRead;
  ops.write = OnWrite;
  ops.truncate = OnTruncate;
  ops.release = OnRelease;
  ops.statfs = OnStatfs;
  ops.chmod = OnChmod;
  ops.chown = OnChown;
  ops.utimens = OnUtimens;
  return ops;
}

// ---- mounting --------------------------------------------------------------------------------

void Unmount() {
  if (!g_fuse) return;
  {
    // Questions still waiting fail (the Dart side may be gone).
    std::lock_guard<std::mutex> lock(g_calls_mutex);
    for (const auto& call : g_calls) Finish(call, nullptr, "Easy MAM is closing.", 0);
  }
  fuse_exit(g_fuse);
  fuse_unmount(g_fuse);
  if (g_loop.joinable()) g_loop.join();
  fuse_destroy(g_fuse);
  g_fuse = nullptr;
  std::lock_guard<std::mutex> lock(g_mutex);
  g_listings.clear();
}

std::string Mount(const std::string& root) {
  Unmount();
  g_staging_dir = std::string(g_get_user_cache_dir()) + "/easy-mam/cloud-folder";
  g_mkdir_with_parents(g_staging_dir.c_str(), 0700);
  // Left mounted by a run that ended suddenly: let go first.
  struct stat st;
  if (stat(root.c_str(), &st) != 0 && errno == ENOTCONN) {
    gchar* argv[] = {const_cast<gchar*>("fusermount3"), const_cast<gchar*>("-uz"), const_cast<gchar*>(root.c_str()),
                     nullptr};
    g_spawn_sync(nullptr, argv, nullptr, G_SPAWN_SEARCH_PATH, nullptr, nullptr, nullptr, nullptr, nullptr, nullptr);
  }
  g_mkdir_with_parents(root.c_str(), 0700);
  struct fuse_args args = FUSE_ARGS_INIT(0, nullptr);
  fuse_opt_add_arg(&args, "easymam");
  fuse_opt_add_arg(&args, "-o");
  fuse_opt_add_arg(&args, "fsname=easymam,subtype=easymam,default_permissions");
  auto ops = Operations();
  g_fuse = fuse_new(&args, &ops, sizeof(ops), nullptr);
  fuse_opt_free_args(&args);
  if (!g_fuse) return "FUSE could not start.";
  if (fuse_mount(g_fuse, root.c_str()) != 0) {
    fuse_destroy(g_fuse);
    g_fuse = nullptr;
    return "The Easy MAM folder could not be mounted (is FUSE allowed for this user?).";
  }
  {
    std::lock_guard<std::mutex> lock(g_calls_mutex);
    g_shutting_down = false;
  }
  g_root = root;
  struct fuse* fuse = g_fuse;
  g_loop = std::thread([fuse]() { fuse_loop_mt(fuse, 0); });
  return std::string();
}

bool Available() { return access("/dev/fuse", R_OK | W_OK) == 0; }

}  // namespace

#endif  // HAVE_FUSE3

namespace {

// A reply sent from the main loop after work done elsewhere.
struct Reply {
  FlMethodCall* call;
  std::string error;
};

gboolean SendReply(gpointer data) {
  auto* reply = static_cast<Reply*>(data);
  if (reply->error.empty()) {
    fl_method_call_respond_success(reply->call, nullptr, nullptr);
  } else {
    fl_method_call_respond_error(reply->call, "sync_root", reply->error.c_str(), nullptr, nullptr);
  }
  g_object_unref(reply->call);
  delete reply;
  return G_SOURCE_REMOVE;
}

void HandleCall(FlMethodChannel*, FlMethodCall* call, gpointer) {
  const gchar* method = fl_method_call_get_name(call);
  FlValue* args = fl_method_call_get_args(call);
#ifdef HAVE_FUSE3
  auto string_arg = [&](const char* key) -> std::string {
    FlValue* v = args && fl_value_get_type(args) == FL_VALUE_TYPE_MAP ? fl_value_lookup_string(args, key) : nullptr;
    return v && fl_value_get_type(v) == FL_VALUE_TYPE_STRING ? fl_value_get_string(v) : std::string();
  };
  if (strcmp(method, "available") == 0) {
    fl_method_call_respond_success(call, fl_value_new_bool(Available()), nullptr);
  } else if (strcmp(method, "start") == 0) {
    // Mounting and unmounting wait for FUSE threads, which wait for this loop: elsewhere.
    auto root = string_arg("root");
    auto* reply = new Reply{FL_METHOD_CALL(g_object_ref(call)), std::string()};
    std::thread([root, reply]() {
      reply->error = Mount(root);
      g_idle_add(SendReply, reply);
    }).detach();
  } else if (strcmp(method, "stop") == 0) {
    auto* reply = new Reply{FL_METHOD_CALL(g_object_ref(call)), std::string()};
    std::thread([reply]() {
      Unmount();
      g_idle_add(SendReply, reply);
    }).detach();
  } else if (strcmp(method, "apply") == 0) {
    Forget(string_arg("path"));
    fl_method_call_respond_success(call, nullptr, nullptr);
  } else {
    fl_method_call_respond_not_implemented(call, nullptr);
  }
#else
  if (strcmp(method, "available") == 0) {
    fl_method_call_respond_success(call, fl_value_new_bool(false), nullptr);
  } else {
    (void)args;
    fl_method_call_respond_not_implemented(call, nullptr);
  }
#endif
}

}  // namespace

void cloud_fuse_register(FlBinaryMessenger* messenger) {
  g_autoptr(FlStandardMethodCodec) codec = fl_standard_method_codec_new();
  g_channel = fl_method_channel_new(messenger, "easymam/syncroot", FL_METHOD_CODEC(codec));
  fl_method_channel_set_method_call_handler(g_channel, HandleCall, nullptr, nullptr);
}

void cloud_fuse_stop() {
#ifdef HAVE_FUSE3
  {
    std::lock_guard<std::mutex> lock(g_calls_mutex);
    g_shutting_down = true;
  }
  Unmount();
#endif
  g_clear_object(&g_channel);
}
