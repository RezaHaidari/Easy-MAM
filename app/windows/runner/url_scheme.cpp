#include "url_scheme.h"

#include <flutter/encodable_value.h>
#include <flutter/method_channel.h>
#include <flutter/standard_method_codec.h>
#include <shellapi.h>

#include <memory>

#include "utils.h"

namespace {

constexpr wchar_t kScheme[] = L"easymam";
constexpr wchar_t kSchemeKey[] = L"Software\\Classes\\easymam";
// The main window (win32_window.cpp's class, main.cpp's title).
constexpr wchar_t kWindowClass[] = L"FLUTTER_RUNNER_WIN32_WINDOW";
constexpr wchar_t kWindowTitle[] = L"Easy MAM";
// Marks WM_COPYDATA messages that carry an address ('EMAU').
constexpr ULONG_PTR kUrlCopyData = 0x454D4155;

std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>> g_channel;

void SetString(const std::wstring& key, const wchar_t* name, const std::wstring& value) {
  RegSetKeyValueW(HKEY_CURRENT_USER, key.c_str(), name, REG_SZ, value.c_str(),
                  static_cast<DWORD>((value.size() + 1) * sizeof(wchar_t)));
}

}  // namespace

void RegisterUrlScheme() {
  wchar_t exe[MAX_PATH];
  if (!GetModuleFileNameW(nullptr, exe, MAX_PATH)) return;
  const std::wstring key = kSchemeKey;
  SetString(key, nullptr, L"URL:Easy MAM");
  SetString(key, L"URL Protocol", L"");
  SetString(key + L"\\DefaultIcon", nullptr, std::wstring(exe) + L",0");
  SetString(key + L"\\shell\\open\\command", nullptr, L"\"" + std::wstring(exe) + L"\" \"%1\"");
}

void UnregisterUrlScheme() { RegDeleteTreeW(HKEY_CURRENT_USER, kSchemeKey); }

std::optional<std::wstring> UrlArgument() {
  int argc = 0;
  wchar_t** argv = CommandLineToArgvW(GetCommandLineW(), &argc);
  if (!argv) return std::nullopt;
  std::optional<std::wstring> url;
  const std::wstring prefix = std::wstring(kScheme) + L":";
  for (int i = 1; i < argc && !url; i++) {
    if (_wcsnicmp(argv[i], prefix.c_str(), prefix.size()) == 0) url = argv[i];
  }
  LocalFree(argv);
  return url;
}

bool ForwardUrlToRunningApp(const std::wstring& url) {
  HWND window = FindWindowW(kWindowClass, kWindowTitle);
  if (!window) return false;
  COPYDATASTRUCT data{};
  data.dwData = kUrlCopyData;
  data.cbData = static_cast<DWORD>((url.size() + 1) * sizeof(wchar_t));
  data.lpData = const_cast<wchar_t*>(url.c_str());
  DWORD_PTR result = 0;
  if (!SendMessageTimeoutW(window, WM_COPYDATA, 0, reinterpret_cast<LPARAM>(&data), SMTO_ABORTIFHUNG, 5000,
                           &result)) {
    return false;
  }
  // Back to the app after the browser (this process may bring it forward).
  if (IsWindowVisible(window)) {
    if (IsIconic(window)) ShowWindow(window, SW_RESTORE);
    SetForegroundWindow(window);
  }
  return true;
}

void RegisterUrlChannel(flutter::BinaryMessenger* messenger) {
  g_channel = std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
      messenger, "easymam/platform", &flutter::StandardMethodCodec::GetInstance());
}

bool HandleUrlMessage(UINT message, WPARAM, LPARAM lparam) {
  if (message != WM_COPYDATA) return false;
  auto* data = reinterpret_cast<const COPYDATASTRUCT*>(lparam);
  if (!data || data->dwData != kUrlCopyData || data->cbData < sizeof(wchar_t)) return false;
  std::wstring url(static_cast<const wchar_t*>(data->lpData), data->cbData / sizeof(wchar_t));
  url.resize(wcsnlen(url.c_str(), url.size()));
  if (g_channel) {
    g_channel->InvokeMethod("authCallback", std::make_unique<flutter::EncodableValue>(Utf8FromUtf16(url.c_str())));
  }
  return true;
}
