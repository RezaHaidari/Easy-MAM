#include "cloud_sync_root.h"

// clang-format off
#include <windows.h>
#include <winternl.h>
#include <cfapi.h>
#include <shlobj.h>
// clang-format on

#include <flutter/encodable_value.h>
#include <flutter/method_channel.h>
#include <flutter/method_result_functions.h>
#include <flutter/standard_method_codec.h>

#include <algorithm>
#include <atomic>
#include <chrono>
#include <deque>
#include <filesystem>
#include <functional>
#include <future>
#include <map>
#include <memory>
#include <mutex>
#include <optional>
#include <set>
#include <string>
#include <thread>
#include <vector>

#pragma comment(lib, "cldapi.lib")

// The size CfExecute expects for one CF_OPERATION_PARAMETERS member; Microsoft's
// documented helper, which some Windows SDKs leave out of cfapi.h.
#ifndef CF_SIZE_OF_OP_PARAM
#define CF_SIZE_OF_OP_PARAM(field) \
  (FIELD_OFFSET(CF_OPERATION_PARAMETERS, field) + RTL_FIELD_SIZE(CF_OPERATION_PARAMETERS, field))
#endif

namespace {

using flutter::EncodableList;
using flutter::EncodableMap;
using flutter::EncodableValue;

constexpr UINT kRunTask = WM_APP + 0x51;
constexpr NTSTATUS kStatusOk = 0;
constexpr NTSTATUS kStatusFailed = static_cast<NTSTATUS>(0xC0000001L);  // STATUS_UNSUCCESSFUL
constexpr NTSTATUS kStatusDenied = static_cast<NTSTATUS>(0xC0000022L);  // STATUS_ACCESS_DENIED

// Identifies Easy MAM as a cloud files provider (and its Explorer sidebar entry).
constexpr GUID kProviderId = {0x6d3b2c1e, 0x8a4f, 0x4c2e, {0x9b, 0x61, 0x2f, 0x7e, 0x3a, 0x51, 0xc4, 0x08}};
constexpr wchar_t kNavClsid[] = L"{6D3B2C1E-8A4F-4C2E-9B61-2F7E3A51C408}";

HWND g_window = nullptr;
std::unique_ptr<flutter::MethodChannel<EncodableValue>> g_channel;

std::mutex g_mutex;
CF_CONNECTION_KEY g_connection{};
bool g_connected = false;
std::wstring g_root;  // C:\Users\me\Easy MAM
int64_t g_project = 0;
const DWORD g_pid = GetCurrentProcessId();

// Paths (relative, lower case) this process changes itself: their notifications are
// acknowledged without asking the cloud.
std::set<std::wstring> g_ours;

// ---- strings ----------------------------------------------------------------------------------

std::string Utf8(const std::wstring& s) {
  if (s.empty()) return {};
  int n = WideCharToMultiByte(CP_UTF8, 0, s.data(), static_cast<int>(s.size()), nullptr, 0, nullptr, nullptr);
  std::string out(n, '\0');
  WideCharToMultiByte(CP_UTF8, 0, s.data(), static_cast<int>(s.size()), out.data(), n, nullptr, nullptr);
  return out;
}

std::wstring Wide(const std::string& s) {
  if (s.empty()) return {};
  int n = MultiByteToWideChar(CP_UTF8, 0, s.data(), static_cast<int>(s.size()), nullptr, 0);
  std::wstring out(n, L'\0');
  MultiByteToWideChar(CP_UTF8, 0, s.data(), static_cast<int>(s.size()), out.data(), n);
  return out;
}

std::wstring Lower(std::wstring s) {
  std::transform(s.begin(), s.end(), s.begin(), [](wchar_t c) { return static_cast<wchar_t>(towlower(c)); });
  return s;
}

// `Projects/Day 1/clip.mp4` (relative to the root, `/` between names) from a full path, or
// from a Cloud Files normalized path (`\Users\me\Easy MAM\…`, without the drive). Empty
// optional when outside the folder.
std::optional<std::wstring> Relative(const std::wstring& path) {
  std::wstring root;
  {
    std::lock_guard<std::mutex> lock(g_mutex);
    root = g_root;
  }
  std::wstring candidates[2] = {root, root.size() > 2 && root[1] == L':' ? root.substr(2) : root};
  for (const auto& r : candidates) {
    if (r.empty()) continue;
    std::wstring lp = Lower(path), lr = Lower(r);
    if (lp == lr) return std::wstring();
    if (lp.size() > lr.size() && lp.compare(0, lr.size(), lr) == 0 && (lp[lr.size()] == L'\\' || lp[lr.size()] == L'/')) {
      std::wstring rest = path.substr(r.size() + 1);
      std::replace(rest.begin(), rest.end(), L'\\', L'/');
      return rest;
    }
  }
  return std::nullopt;
}

std::wstring FullPath(const std::wstring& relative) {
  std::wstring rel = relative;
  std::replace(rel.begin(), rel.end(), L'/', L'\\');
  std::lock_guard<std::mutex> lock(g_mutex);
  return rel.empty() ? g_root : g_root + L"\\" + rel;
}

// Names Explorer and editors make for themselves (kept on this PC).
bool Excluded(const std::wstring& relative) {
  auto slash = relative.find_last_of(L'/');
  std::wstring name = Lower(slash == std::wstring::npos ? relative : relative.substr(slash + 1));
  return name.empty() || name[0] == L'.' || name[0] == L'~' || name == L"desktop.ini" || name == L"thumbs.db" ||
         (name.size() > 4 && name.compare(name.size() - 4, 4, L".tmp") == 0);
}

int64_t AsInt(const EncodableValue& v) {
  if (auto i = std::get_if<int32_t>(&v)) return *i;
  if (auto l = std::get_if<int64_t>(&v)) return *l;
  return 0;
}

const EncodableValue* Field(const EncodableMap& map, const char* key) {
  auto it = map.find(EncodableValue(key));
  return it == map.end() ? nullptr : &it->second;
}

std::string StringField(const EncodableMap& map, const char* key) {
  auto v = Field(map, key);
  auto s = v ? std::get_if<std::string>(v) : nullptr;
  return s ? *s : std::string();
}

LARGE_INTEGER FileTimeFromMs(int64_t ms) {
  LARGE_INTEGER t;
  t.QuadPart = ms > 0 ? (ms + 11644473600000LL) * 10000LL : 0;
  return t;
}

// ---- asking the Dart side ---------------------------------------------------------------------

struct Answer {
  bool ok = false;
  EncodableValue value;
  std::string error;
};

// Runs [task] on the platform thread (the channel lives there).
void RunOnPlatform(std::function<void()> task) {
  auto* boxed = new std::function<void()>(std::move(task));
  if (!g_window || !PostMessage(g_window, kRunTask, 0, reinterpret_cast<LPARAM>(boxed))) delete boxed;
}

void Ask(const std::string& method, EncodableMap args, std::function<void(Answer)> done) {
  RunOnPlatform([method, args = std::move(args), done]() mutable {
    if (!g_channel) {
      done({false, {}, "Easy MAM is not running."});
      return;
    }
    auto result = std::make_unique<flutter::MethodResultFunctions<EncodableValue>>(
        [done](const EncodableValue* v) { done({true, v ? *v : EncodableValue(), ""}); },
        [done](const std::string&, const std::string& message, const EncodableValue*) {
          done({false, {}, message});
        },
        [done]() { done({false, {}, "Not available."}); });
    g_channel->InvokeMethod(method, std::make_unique<EncodableValue>(EncodableMap(std::move(args))),
                            std::move(result));
  });
}

// From a worker thread only (it waits for the platform thread).
Answer AskAndWait(const std::string& method, EncodableMap args) {
  auto promise = std::make_shared<std::promise<Answer>>();
  auto future = promise->get_future();
  Ask(method, std::move(args), [promise](Answer a) { promise->set_value(std::move(a)); });
  if (future.wait_for(std::chrono::minutes(30)) != std::future_status::ready) return {false, {}, "Timed out."};
  return future.get();
}

// ---- placeholders -----------------------------------------------------------------------------

// What the Dart side lists, as placeholders (the strings they point to live in [names] and
// [ids] while the array is used).
struct Placeholders {
  std::vector<std::wstring> names;
  std::vector<std::string> ids;
  std::vector<CF_PLACEHOLDER_CREATE_INFO> infos;

  explicit Placeholders(const EncodableList& entries) {
    names.reserve(entries.size());
    ids.reserve(entries.size());
    for (const auto& e : entries) {
      auto map = std::get_if<EncodableMap>(&e);
      if (!map) continue;
      names.push_back(Wide(StringField(*map, "name")));
      ids.push_back(StringField(*map, "id"));
    }
    size_t i = 0;
    for (const auto& e : entries) {
      auto map = std::get_if<EncodableMap>(&e);
      if (!map) continue;
      CF_PLACEHOLDER_CREATE_INFO info{};
      bool folder = Field(*map, "folder") && std::get_if<bool>(Field(*map, "folder")) &&
                    std::get<bool>(*Field(*map, "folder"));
      info.RelativeFileName = names[i].c_str();
      info.FileIdentity = ids[i].data();
      info.FileIdentityLength = static_cast<DWORD>(ids[i].size());
      auto modified = Field(*map, "modified") ? AsInt(*Field(*map, "modified")) : 0;
      auto time = FileTimeFromMs(modified);
      info.FsMetadata.BasicInfo.CreationTime = time;
      info.FsMetadata.BasicInfo.LastWriteTime = time;
      info.FsMetadata.BasicInfo.LastAccessTime = time;
      info.FsMetadata.BasicInfo.ChangeTime = time;
      info.FsMetadata.BasicInfo.FileAttributes = folder ? FILE_ATTRIBUTE_DIRECTORY : FILE_ATTRIBUTE_NORMAL;
      info.FsMetadata.FileSize.QuadPart = folder || !Field(*map, "size") ? 0 : AsInt(*Field(*map, "size"));
      // Folders are listed when first opened; files are filled when first read.
      info.Flags = CF_PLACEHOLDER_CREATE_FLAG_MARK_IN_SYNC;
      infos.push_back(info);
      ++i;
    }
  }
};

// A copy of what a callback needs after it has returned (the info it got is gone by then).
struct Request {
  CF_CONNECTION_KEY connection;
  CF_TRANSFER_KEY transfer;
  CF_REQUEST_KEY request;
  std::wstring path;
  int64_t size;

  explicit Request(const CF_CALLBACK_INFO* info)
      : connection(info->ConnectionKey),
        transfer(info->TransferKey),
        request(info->RequestKey),
        path(info->NormalizedPath ? info->NormalizedPath : L""),
        size(info->FileSize.QuadPart) {}

  void Execute(CF_OPERATION_TYPE type, CF_OPERATION_PARAMETERS& params) const {
    CF_OPERATION_INFO op{};
    op.StructSize = sizeof(op);
    op.Type = type;
    op.ConnectionKey = connection;
    op.TransferKey = transfer;
    op.RequestKey = request;
    CfExecute(&op, &params);
  }
};

// A folder opened for the first time: its contents, from the cloud.
void CALLBACK OnFetchPlaceholders(const CF_CALLBACK_INFO* info, const CF_CALLBACK_PARAMETERS*) {
  Request request(info);
  auto relative = Relative(request.path).value_or(L"");
  Ask("list", {{EncodableValue("path"), EncodableValue(Utf8(relative))}}, [request](Answer a) {
    std::thread([request, a]() {
      CF_OPERATION_PARAMETERS params{};
      params.ParamSize = CF_SIZE_OF_OP_PARAM(TransferPlaceholders);
      auto list = a.ok ? std::get_if<EncodableList>(&a.value) : nullptr;
      if (!list) {
        params.TransferPlaceholders.CompletionStatus = kStatusFailed;
        request.Execute(CF_OPERATION_TYPE_TRANSFER_PLACEHOLDERS, params);
        return;
      }
      Placeholders placeholders(*list);
      params.TransferPlaceholders.Flags = CF_OPERATION_TRANSFER_PLACEHOLDERS_FLAG_DISABLE_ON_DEMAND_POPULATION;
      params.TransferPlaceholders.CompletionStatus = kStatusOk;
      params.TransferPlaceholders.PlaceholderTotalCount.QuadPart = static_cast<LONGLONG>(placeholders.infos.size());
      params.TransferPlaceholders.PlaceholderArray = placeholders.infos.data();
      params.TransferPlaceholders.PlaceholderCount = static_cast<DWORD>(placeholders.infos.size());
      request.Execute(CF_OPERATION_TYPE_TRANSFER_PLACEHOLDERS, params);
    }).detach();
  });
}

// A file opened: the Dart side downloads it (into its cache), then its bytes go to Windows.
// While the download runs, progress reports keep the request from timing out.
void CALLBACK OnFetchData(const CF_CALLBACK_INFO* info, const CF_CALLBACK_PARAMETERS* params) {
  Request request(info);
  const int64_t offset = params->FetchData.RequiredFileOffset.QuadPart;
  auto waiting = std::make_shared<std::atomic<bool>>(true);
  std::thread([request, waiting]() {
    while (waiting->load()) {
      LARGE_INTEGER total, done;
      total.QuadPart = request.size;
      done.QuadPart = 0;
      CfReportProviderProgress(request.connection, request.transfer, total, done);
      for (int i = 0; i < 50 && waiting->load(); ++i) std::this_thread::sleep_for(std::chrono::milliseconds(200));
    }
  }).detach();
  auto relative = Relative(request.path).value_or(L"");
  Ask("fetch", {{EncodableValue("path"), EncodableValue(Utf8(relative))}}, [request, offset, waiting](Answer a) {
    waiting->store(false);
    std::thread([request, offset, a]() {
      CF_OPERATION_PARAMETERS params{};
      params.ParamSize = CF_SIZE_OF_OP_PARAM(TransferData);
      auto local = a.ok ? std::get_if<std::string>(&a.value) : nullptr;
      HANDLE file = local ? CreateFileW(Wide(*local).c_str(), GENERIC_READ, FILE_SHARE_READ, nullptr, OPEN_EXISTING,
                                        FILE_FLAG_SEQUENTIAL_SCAN, nullptr)
                          : INVALID_HANDLE_VALUE;
      auto fail = [&]() {
        params.TransferData.CompletionStatus = kStatusFailed;
        params.TransferData.Offset.QuadPart = offset;
        params.TransferData.Length.QuadPart = request.size - offset;
        request.Execute(CF_OPERATION_TYPE_TRANSFER_DATA, params);
      };
      if (file == INVALID_HANDLE_VALUE) {
        fail();
        return;
      }
      // From the requested offset to the end, in 4 MB pieces (4 KB-aligned but the last).
      constexpr DWORD kChunk = 4 * 1024 * 1024;
      std::vector<char> buffer(kChunk);
      LARGE_INTEGER position;
      position.QuadPart = offset;
      SetFilePointerEx(file, position, nullptr, FILE_BEGIN);
      int64_t at = offset;
      while (at < request.size) {
        DWORD read = 0;
        if (!ReadFile(file, buffer.data(), kChunk, &read, nullptr) || read == 0) break;
        params.TransferData.CompletionStatus = kStatusOk;
        params.TransferData.Buffer = buffer.data();
        params.TransferData.Offset.QuadPart = at;
        params.TransferData.Length.QuadPart = read;
        request.Execute(CF_OPERATION_TYPE_TRANSFER_DATA, params);
        at += read;
      }
      CloseHandle(file);
      if (at < request.size) fail();  // the cloud's size and the download differ
    }).detach();
  });
}

void CALLBACK OnCancelFetchData(const CF_CALLBACK_INFO*, const CF_CALLBACK_PARAMETERS*) {
  // The download finishes in the cache anyway (the next open is instant).
}

bool TakeOurs(const std::wstring& relative) {
  std::lock_guard<std::mutex> lock(g_mutex);
  return g_ours.erase(Lower(relative)) > 0;
}

void MarkOurs(const std::wstring& relative) {
  std::lock_guard<std::mutex> lock(g_mutex);
  g_ours.insert(Lower(relative));
}

// Deleted in Explorer: files to the project's recycle bin, folders deleted in the cloud.
// Refused by the cloud: the item stays.
void CALLBACK OnNotifyDelete(const CF_CALLBACK_INFO* info, const CF_CALLBACK_PARAMETERS*) {
  Request request(info);
  auto relative = Relative(request.path);
  auto ack = [request](NTSTATUS status) {
    CF_OPERATION_PARAMETERS params{};
    params.ParamSize = CF_SIZE_OF_OP_PARAM(AckDelete);
    params.AckDelete.CompletionStatus = status;
    request.Execute(CF_OPERATION_TYPE_ACK_DELETE, params);
  };
  bool ours = info->ProcessInfo && info->ProcessInfo->ProcessId == g_pid;
  if (!relative || relative->empty() || ours || TakeOurs(*relative) || Excluded(*relative)) {
    ack(kStatusOk);
    return;
  }
  Ask("delete", {{EncodableValue("path"), EncodableValue(Utf8(*relative))}},
      [ack](Answer a) { ack(a.ok ? kStatusOk : kStatusDenied); });
}

// Renamed or moved in Explorer: the same in the cloud. Moved out of the folder: deleted there.
void CALLBACK OnNotifyRename(const CF_CALLBACK_INFO* info, const CF_CALLBACK_PARAMETERS* params) {
  Request request(info);
  auto from = Relative(request.path);
  auto to = Relative(params->Rename.TargetPath ? params->Rename.TargetPath : L"");
  auto ack = [request](NTSTATUS status) {
    CF_OPERATION_PARAMETERS p{};
    p.ParamSize = CF_SIZE_OF_OP_PARAM(AckRename);
    p.AckRename.CompletionStatus = status;
    request.Execute(CF_OPERATION_TYPE_ACK_RENAME, p);
  };
  bool ours = info->ProcessInfo && info->ProcessInfo->ProcessId == g_pid;
  if (!from || from->empty() || ours || Excluded(*from)) {
    ack(kStatusOk);
    return;
  }
  EncodableMap args{{EncodableValue("path"), EncodableValue(Utf8(*from))}};
  std::string method = "delete";
  if (to) {
    method = "rename";
    args[EncodableValue("to")] = EncodableValue(Utf8(*to));
  }
  Ask(method, std::move(args), [ack](Answer a) { ack(a.ok ? kStatusOk : kStatusDenied); });
}

// ---- files added or changed in the folder -----------------------------------------------------

// Looks for new files and folders (and files whose content changed) and sends them to the
// cloud; each becomes a placeholder in step with its cloud copy.
class Watcher {
 public:
  void Start(const std::wstring& root) {
    Stop();
    running_ = true;
    directory_ = CreateFileW(root.c_str(), FILE_LIST_DIRECTORY, FILE_SHARE_READ | FILE_SHARE_WRITE | FILE_SHARE_DELETE,
                             nullptr, OPEN_EXISTING, FILE_FLAG_BACKUP_SEMANTICS, nullptr);
    if (directory_ == INVALID_HANDLE_VALUE) return;
    reader_ = std::thread([this]() { Read(); });
    worker_ = std::thread([this]() { Work(); });
  }

  void Stop() {
    running_ = false;
    // The reader waits in a blocking ReadDirectoryChangesW: cancelled from here.
    if (reader_.joinable()) {
      CancelSynchronousIo(reader_.native_handle());
      reader_.join();
    }
    if (directory_ != INVALID_HANDLE_VALUE) {
      CloseHandle(directory_);
      directory_ = INVALID_HANDLE_VALUE;
    }
    if (worker_.joinable()) worker_.join();
    std::lock_guard<std::mutex> lock(mutex_);
    pending_.clear();
  }

  ~Watcher() { Stop(); }

 private:
  void Read() {
    std::vector<BYTE> buffer(64 * 1024);
    while (running_) {
      DWORD bytes = 0;
      if (!ReadDirectoryChangesW(directory_, buffer.data(), static_cast<DWORD>(buffer.size()), TRUE,
                                 FILE_NOTIFY_CHANGE_FILE_NAME | FILE_NOTIFY_CHANGE_DIR_NAME |
                                     FILE_NOTIFY_CHANGE_LAST_WRITE | FILE_NOTIFY_CHANGE_SIZE,
                                 &bytes, nullptr, nullptr)) {
        break;
      }
      if (bytes == 0) continue;
      auto* entry = reinterpret_cast<FILE_NOTIFY_INFORMATION*>(buffer.data());
      while (true) {
        std::wstring name(entry->FileName, entry->FileNameLength / sizeof(wchar_t));
        if (entry->Action == FILE_ACTION_ADDED || entry->Action == FILE_ACTION_MODIFIED ||
            entry->Action == FILE_ACTION_RENAMED_NEW_NAME) {
          std::replace(name.begin(), name.end(), L'\\', L'/');
          std::lock_guard<std::mutex> lock(mutex_);
          pending_[name] = std::chrono::steady_clock::now();
        }
        if (entry->NextEntryOffset == 0) break;
        entry = reinterpret_cast<FILE_NOTIFY_INFORMATION*>(reinterpret_cast<BYTE*>(entry) + entry->NextEntryOffset);
      }
    }
  }

  // Changes settle for 2 s (a copy in progress), then are handled one at a time, parents
  // before what is inside them.
  void Work() {
    while (running_) {
      std::this_thread::sleep_for(std::chrono::milliseconds(500));
      std::vector<std::wstring> ready;
      {
        std::lock_guard<std::mutex> lock(mutex_);
        auto now = std::chrono::steady_clock::now();
        for (auto it = pending_.begin(); it != pending_.end();) {
          if (now - it->second > std::chrono::seconds(2)) {
            ready.push_back(it->first);
            it = pending_.erase(it);
          } else {
            ++it;
          }
        }
      }
      std::sort(ready.begin(), ready.end(), [](const std::wstring& a, const std::wstring& b) {
        return std::count(a.begin(), a.end(), L'/') < std::count(b.begin(), b.end(), L'/');
      });
      for (const auto& relative : ready) {
        if (!running_) return;
        if (!Handle(relative)) {
          std::lock_guard<std::mutex> lock(mutex_);  // in use: tried again shortly
          pending_[relative] = std::chrono::steady_clock::now();
        }
      }
    }
  }

  // False when the file is still being written.
  bool Handle(const std::wstring& relative) {
    if (Excluded(relative)) return true;
    auto full = FullPath(relative);
    DWORD attributes = GetFileAttributesW(full.c_str());
    if (attributes == INVALID_FILE_ATTRIBUTES) return true;  // gone again
    if (attributes & (FILE_ATTRIBUTE_HIDDEN | FILE_ATTRIBUTE_SYSTEM | FILE_ATTRIBUTE_TEMPORARY)) return true;
    bool folder = (attributes & FILE_ATTRIBUTE_DIRECTORY) != 0;
    HANDLE handle = CreateFileW(full.c_str(), FILE_READ_DATA | FILE_READ_ATTRIBUTES | FILE_WRITE_ATTRIBUTES | WRITE_DAC,
                                folder ? FILE_SHARE_READ | FILE_SHARE_WRITE | FILE_SHARE_DELETE : FILE_SHARE_READ,
                                nullptr, OPEN_EXISTING, FILE_FLAG_BACKUP_SEMANTICS, nullptr);
    if (handle == INVALID_HANDLE_VALUE) return GetLastError() != ERROR_SHARING_VIOLATION;
    BYTE buffer[sizeof(CF_PLACEHOLDER_BASIC_INFO) + 256];
    DWORD returned = 0;
    HRESULT state = CfGetPlaceholderInfo(handle, CF_PLACEHOLDER_INFO_BASIC, buffer, sizeof(buffer), &returned);
    if (state == HRESULT_FROM_WIN32(ERROR_NOT_A_CLOUD_FILE)) {
      // Not a placeholder yet: new here.
      EncodableMap args{{EncodableValue("path"), EncodableValue(Utf8(relative))},
                        {EncodableValue("folder"), EncodableValue(folder)}};
      if (!folder) args[EncodableValue("file")] = EncodableValue(Utf8(full));
      auto a = AskAndWait("create", std::move(args));
      auto entry = a.ok ? std::get_if<EncodableMap>(&a.value) : nullptr;
      if (entry) {
        auto id = StringField(*entry, "id");
        CfConvertToPlaceholder(handle, id.data(), static_cast<DWORD>(id.size()),
                               CF_CONVERT_FLAG_MARK_IN_SYNC |
                                   (folder ? CF_CONVERT_FLAG_ENABLE_ON_DEMAND_POPULATION : CF_CONVERT_FLAG_NONE),
                               nullptr, nullptr);
      }
    } else if (SUCCEEDED(state) && !folder) {
      auto* info = reinterpret_cast<CF_PLACEHOLDER_BASIC_INFO*>(buffer);
      if (info->InSyncState == CF_IN_SYNC_STATE_NOT_IN_SYNC) {
        // Changed here: a new version in the cloud.
        auto a = AskAndWait("replace", {{EncodableValue("path"), EncodableValue(Utf8(relative))},
                                        {EncodableValue("file"), EncodableValue(Utf8(full))}});
        auto entry = a.ok ? std::get_if<EncodableMap>(&a.value) : nullptr;
        if (entry) {
          auto id = StringField(*entry, "id");
          CfUpdatePlaceholder(handle, nullptr, id.data(), static_cast<DWORD>(id.size()), nullptr, 0,
                              CF_UPDATE_FLAG_MARK_IN_SYNC, nullptr, nullptr);
        }
      }
    }
    CloseHandle(handle);
    return true;
  }

  std::atomic<bool> running_{false};
  HANDLE directory_ = INVALID_HANDLE_VALUE;
  std::thread reader_, worker_;
  std::mutex mutex_;
  std::map<std::wstring, std::chrono::steady_clock::time_point> pending_;
};

Watcher g_watcher;

// ---- the Explorer sidebar ---------------------------------------------------------------------

void SetValue(HKEY root, const std::wstring& key, const wchar_t* name, const std::wstring& value) {
  RegSetKeyValueW(root, key.c_str(), name, REG_SZ, value.c_str(), static_cast<DWORD>((value.size() + 1) * sizeof(wchar_t)));
}

void SetValue(HKEY root, const std::wstring& key, const wchar_t* name, DWORD value) {
  RegSetKeyValueW(root, key.c_str(), name, REG_DWORD, &value, sizeof(value));
}

// "Easy MAM" in Explorer's navigation pane, as OneDrive and Dropbox add themselves.
void AddToSidebar(const std::wstring& root, const std::wstring& name) {
  wchar_t exe[MAX_PATH];
  GetModuleFileNameW(nullptr, exe, MAX_PATH);
  const std::wstring clsid = std::wstring(L"Software\\Classes\\CLSID\\") + kNavClsid;
  SetValue(HKEY_CURRENT_USER, clsid, nullptr, name);
  SetValue(HKEY_CURRENT_USER, clsid, L"System.IsPinnedToNameSpaceTree", 1);
  SetValue(HKEY_CURRENT_USER, clsid, L"SortOrderIndex", 0x42);
  SetValue(HKEY_CURRENT_USER, clsid + L"\\DefaultIcon", nullptr, std::wstring(exe) + L",0");
  SetValue(HKEY_CURRENT_USER, clsid + L"\\InProcServer32", nullptr, L"%SystemRoot%\\system32\\shell32.dll");
  SetValue(HKEY_CURRENT_USER, clsid + L"\\Instance", L"CLSID", L"{0E5AAE11-A475-4c5b-AB00-C66DE400274E}");
  SetValue(HKEY_CURRENT_USER, clsid + L"\\Instance\\InitPropertyBag", L"Attributes", 0x11);
  SetValue(HKEY_CURRENT_USER, clsid + L"\\Instance\\InitPropertyBag", L"TargetFolderPath", root);
  SetValue(HKEY_CURRENT_USER, clsid + L"\\ShellFolder", L"FolderValueFlags", 0x28);
  SetValue(HKEY_CURRENT_USER, clsid + L"\\ShellFolder", L"Attributes", 0xF080004D);
  SetValue(HKEY_CURRENT_USER,
           std::wstring(L"Software\\Microsoft\\Windows\\CurrentVersion\\Explorer\\Desktop\\NameSpace\\") + kNavClsid,
           nullptr, name);
  SetValue(HKEY_CURRENT_USER, L"Software\\Microsoft\\Windows\\CurrentVersion\\Explorer\\HideDesktopIcons\\NewStartPanel",
           kNavClsid, 1);
  SHChangeNotify(SHCNE_ASSOCCHANGED, SHCNF_IDLIST, nullptr, nullptr);
}

void RemoveFromSidebar() {
  RegDeleteTreeW(HKEY_CURRENT_USER, (std::wstring(L"Software\\Classes\\CLSID\\") + kNavClsid).c_str());
  RegDeleteTreeW(HKEY_CURRENT_USER,
                 (std::wstring(L"Software\\Microsoft\\Windows\\CurrentVersion\\Explorer\\Desktop\\NameSpace\\") +
                  kNavClsid)
                     .c_str());
  HKEY key;
  if (RegOpenKeyExW(HKEY_CURRENT_USER, L"Software\\Microsoft\\Windows\\CurrentVersion\\Explorer\\HideDesktopIcons\\NewStartPanel",
                    0, KEY_SET_VALUE, &key) == ERROR_SUCCESS) {
    RegDeleteValueW(key, kNavClsid);
    RegCloseKey(key);
  }
  SHChangeNotify(SHCNE_ASSOCCHANGED, SHCNF_IDLIST, nullptr, nullptr);
}

// ---- starting and stopping --------------------------------------------------------------------

std::string ProjectIdentity(int64_t project) { return "easymam-project:" + std::to_string(project); }

// The project the folder at [root] was registered for, if any.
std::optional<std::string> RegisteredIdentity(const std::wstring& root) {
  std::vector<BYTE> buffer(4096);
  DWORD returned = 0;
  if (FAILED(CfGetSyncRootInfoByPath(root.c_str(), CF_SYNC_ROOT_INFO_STANDARD, buffer.data(),
                                     static_cast<DWORD>(buffer.size()), &returned))) {
    return std::nullopt;
  }
  auto* info = reinterpret_cast<CF_SYNC_ROOT_STANDARD_INFO*>(buffer.data());
  return std::string(reinterpret_cast<const char*>(info->SyncRootIdentity), info->SyncRootIdentityLength);
}

void Disconnect() {
  g_watcher.Stop();
  std::lock_guard<std::mutex> lock(g_mutex);
  if (g_connected) {
    CfDisconnectSyncRoot(g_connection);
    g_connected = false;
  }
}

HRESULT Start(const std::wstring& root, const std::wstring& name, int64_t project) {
  Disconnect();
  auto identity = ProjectIdentity(project);
  auto registered = RegisteredIdentity(root);
  if (registered && *registered != identity) {
    // Another project's folder: cleared first (its files are copies of that project's).
    CfUnregisterSyncRoot(root.c_str());
    std::error_code ignored;
    std::filesystem::remove_all(root, ignored);
  }
  CreateDirectoryW(root.c_str(), nullptr);
  {
    std::lock_guard<std::mutex> lock(g_mutex);
    g_root = root;
    g_project = project;
  }
  CF_SYNC_REGISTRATION registration{};
  registration.StructSize = sizeof(registration);
  registration.ProviderName = name.c_str();
  registration.ProviderVersion = L"1.0";
  registration.SyncRootIdentity = identity.data();
  registration.SyncRootIdentityLength = static_cast<DWORD>(identity.size());
  registration.ProviderId = kProviderId;
  CF_SYNC_POLICIES policies{};
  policies.StructSize = sizeof(policies);
  policies.Hydration.Primary = CF_HYDRATION_POLICY_FULL;
  policies.Hydration.Modifier = CF_HYDRATION_POLICY_MODIFIER_NONE;
  policies.Population.Primary = CF_POPULATION_POLICY_FULL;
  policies.Population.Modifier = CF_POPULATION_POLICY_MODIFIER_NONE;
  policies.InSync = CF_INSYNC_POLICY_TRACK_ALL;
  policies.HardLink = CF_HARDLINK_POLICY_NONE;
  policies.PlaceholderManagement = CF_PLACEHOLDER_MANAGEMENT_POLICY_DEFAULT;
  HRESULT hr = CfRegisterSyncRoot(root.c_str(), &registration, &policies, CF_REGISTER_FLAG_UPDATE);
  if (FAILED(hr)) return hr;

  static const CF_CALLBACK_REGISTRATION callbacks[] = {
      {CF_CALLBACK_TYPE_FETCH_PLACEHOLDERS, OnFetchPlaceholders},
      {CF_CALLBACK_TYPE_FETCH_DATA, OnFetchData},
      {CF_CALLBACK_TYPE_CANCEL_FETCH_DATA, OnCancelFetchData},
      {CF_CALLBACK_TYPE_NOTIFY_DELETE, OnNotifyDelete},
      {CF_CALLBACK_TYPE_NOTIFY_RENAME, OnNotifyRename},
      CF_CALLBACK_REGISTRATION_END};
  CF_CONNECTION_KEY key{};
  hr = CfConnectSyncRoot(root.c_str(), callbacks, nullptr,
                         CF_CONNECT_FLAG_REQUIRE_PROCESS_INFO | CF_CONNECT_FLAG_REQUIRE_FULL_FILE_PATH, &key);
  if (FAILED(hr)) return hr;
  {
    std::lock_guard<std::mutex> lock(g_mutex);
    g_connection = key;
    g_connected = true;
  }
  AddToSidebar(root, name);
  g_watcher.Start(root);
  return S_OK;
}

void Stop(bool unregister) {
  std::wstring root;
  {
    std::lock_guard<std::mutex> lock(g_mutex);
    root = g_root;
  }
  Disconnect();
  if (!unregister || root.empty()) return;
  RemoveFromSidebar();
  CfUnregisterSyncRoot(root.c_str());
  // Placeholders and downloaded copies of cloud files: the cloud keeps them.
  std::error_code ignored;
  std::filesystem::remove_all(root, ignored);
}

// The cloud changed in a folder Explorer has open (or opened before): new placeholders,
// removed ones, and files with new content emptied (filled again when next opened).
void Apply(const std::wstring& relative, const EncodableMap& changes) {
  auto folder = FullPath(relative);
  if (GetFileAttributesW(folder.c_str()) == INVALID_FILE_ATTRIBUTES) return;  // not looked into here
  auto prefix = relative.empty() ? std::wstring() : relative + L"/";
  if (auto removed = Field(changes, "removed")) {
    if (auto list = std::get_if<EncodableList>(removed)) {
      for (const auto& n : *list) {
        auto name = std::get_if<std::string>(&n);
        if (!name) continue;
        auto path = prefix + Wide(*name);
        MarkOurs(path);
        std::error_code ignored;
        std::filesystem::remove_all(FullPath(path), ignored);
      }
    }
  }
  if (auto added = Field(changes, "added")) {
    if (auto list = std::get_if<EncodableList>(added)) {
      Placeholders placeholders(*list);
      DWORD processed = 0;
      if (!placeholders.infos.empty()) {
        CfCreatePlaceholders(folder.c_str(), placeholders.infos.data(), static_cast<DWORD>(placeholders.infos.size()),
                             CF_CREATE_FLAG_NONE, &processed);
      }
    }
  }
  if (auto updated = Field(changes, "updated")) {
    if (auto list = std::get_if<EncodableList>(updated)) {
      Placeholders placeholders(*list);
      for (size_t i = 0; i < placeholders.infos.size(); ++i) {
        auto path = FullPath(prefix + placeholders.names[i]);
        HANDLE handle = CreateFileW(path.c_str(), FILE_READ_ATTRIBUTES | FILE_WRITE_ATTRIBUTES | WRITE_DAC,
                                    FILE_SHARE_READ | FILE_SHARE_WRITE | FILE_SHARE_DELETE, nullptr, OPEN_EXISTING,
                                    FILE_FLAG_BACKUP_SEMANTICS, nullptr);
        if (handle == INVALID_HANDLE_VALUE) continue;
        CF_FS_METADATA metadata = placeholders.infos[i].FsMetadata;
        CfUpdatePlaceholder(handle, &metadata, placeholders.ids[i].data(), static_cast<DWORD>(placeholders.ids[i].size()),
                            nullptr, 0, CF_UPDATE_FLAG_DEHYDRATE | CF_UPDATE_FLAG_MARK_IN_SYNC, nullptr, nullptr);
        CloseHandle(handle);
      }
    }
  }
}

// Cloud Files needs Windows 10 version 1709 or later.
bool Available() {
  HMODULE cldapi = LoadLibraryW(L"cldapi.dll");
  if (!cldapi) return false;
  bool ok = GetProcAddress(cldapi, "CfRegisterSyncRoot") != nullptr;
  FreeLibrary(cldapi);
  return ok;
}

void HandleCall(const flutter::MethodCall<EncodableValue>& call,
                std::unique_ptr<flutter::MethodResult<EncodableValue>> result) {
  const auto* args = std::get_if<EncodableMap>(call.arguments());
  const auto& method = call.method_name();
  if (method == "available") {
    result->Success(EncodableValue(Available()));
  } else if (method == "start" && args) {
    auto root = Wide(StringField(*args, "root"));
    auto name = Wide(StringField(*args, "name"));
    auto project = Field(*args, "project") ? AsInt(*Field(*args, "project")) : 0;
    // Registering talks to the file system: off the platform thread.
    std::shared_ptr<flutter::MethodResult<EncodableValue>> shared(std::move(result));
    std::thread([root, name, project, shared]() {
      HRESULT hr = Start(root, name, project);
      RunOnPlatform([hr, shared]() {
        if (SUCCEEDED(hr)) {
          shared->Success();
        } else {
          char code[16];
          snprintf(code, sizeof(code), "0x%08lX", static_cast<unsigned long>(hr));
          shared->Error("sync_root", std::string("Windows refused the Easy MAM folder (") + code + ").");
        }
      });
    }).detach();
  } else if (method == "stop") {
    bool unregister = args && Field(*args, "unregister") && std::get_if<bool>(Field(*args, "unregister")) &&
                      std::get<bool>(*Field(*args, "unregister"));
    std::shared_ptr<flutter::MethodResult<EncodableValue>> shared(std::move(result));
    std::thread([unregister, shared]() {
      Stop(unregister);
      RunOnPlatform([shared]() { shared->Success(); });
    }).detach();
  } else if (method == "apply" && args) {
    auto path = Wide(StringField(*args, "path"));
    EncodableMap changes = *args;
    std::thread([path, changes]() { Apply(path, changes); }).detach();
    result->Success();
  } else {
    result->NotImplemented();
  }
}

}  // namespace

void RegisterCloudSyncRoot(flutter::BinaryMessenger* messenger, HWND window) {
  g_window = window;
  g_channel = std::make_unique<flutter::MethodChannel<EncodableValue>>(
      messenger, "easymam/syncroot", &flutter::StandardMethodCodec::GetInstance());
  g_channel->SetMethodCallHandler(HandleCall);
}

bool HandleCloudSyncRootMessage(UINT message, WPARAM, LPARAM lparam) {
  if (message != kRunTask) return false;
  std::unique_ptr<std::function<void()>> task(reinterpret_cast<std::function<void()>*>(lparam));
  if (task && *task) (*task)();
  return true;
}

void StopCloudSyncRoot() {
  Disconnect();
  g_channel = nullptr;
  g_window = nullptr;
}

void RemoveCloudSyncRootForUninstall() {
  // The folder the Explorer sidebar entry points at is the one the app registered.
  wchar_t path[MAX_PATH];
  DWORD size = sizeof(path);
  const std::wstring bag = std::wstring(L"Software\\Classes\\CLSID\\") + kNavClsid + L"\\Instance\\InitPropertyBag";
  bool found = RegGetValueW(HKEY_CURRENT_USER, bag.c_str(), L"TargetFolderPath", RRF_RT_REG_SZ, nullptr, path,
                            &size) == ERROR_SUCCESS;
  RemoveFromSidebar();
  if (!found) return;
  const std::wstring root = path;
  auto identity = RegisteredIdentity(root);
  if (!identity || identity->rfind("easymam-project:", 0) != 0) return;
  CfUnregisterSyncRoot(root.c_str());
  // As when signing out: placeholders and downloaded copies of cloud files; the cloud keeps them.
  std::error_code ignored;
  std::filesystem::remove_all(root, ignored);
}
