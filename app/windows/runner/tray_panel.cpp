#include "tray_panel.h"

#include <algorithm>
#include <flutter/standard_method_codec.h>
#include <flutter_windows.h>

#include "resource.h"

namespace {
constexpr UINT kTrayCallback = WM_APP + 0x52;
constexpr wchar_t kPanelClass[] = L"EasyMamTrayPanel";
using flutter::EncodableValue;
}  // namespace

TrayPanel::TrayPanel(HWND main, flutter::FlutterViewController* controller)
    : main_(main),
      view_(controller->view()->GetNativeWindow()),
      controller_(controller),
      channel_(controller->engine()->messenger(), "easymam/compact",
               &flutter::StandardMethodCodec::GetInstance()),
      taskbar_created_(RegisterWindowMessageW(L"TaskbarCreated")) {
  icon_.cbSize = sizeof(icon_);
  icon_.hWnd = main_;
  icon_.uID = 1;
  icon_.uFlags = NIF_ICON | NIF_MESSAGE | NIF_TIP | NIF_SHOWTIP;
  icon_.uCallbackMessage = kTrayCallback;
  icon_.hIcon = LoadIconW(GetModuleHandle(nullptr), MAKEINTRESOURCEW(IDI_APP_ICON));
  wcscpy_s(icon_.szTip, L"Easy MAM AI");
  channel_.SetMethodCallHandler([this](const auto& call, auto result) {
    const auto& method = call.method_name();
    if (method == "isCompact") {
      result->Success(EncodableValue(compact_));
    } else if (method == "dismiss") {
      Dismiss();
      result->Success();
    } else if (method == "restore") {
      Restore();
      result->Success();
    } else if (method == "quit") {
      result->Success();
      PostMessage(main_, WM_CLOSE, 0, 0);
    } else {
      result->NotImplemented();
    }
  });
}

TrayPanel::~TrayPanel() {
  channel_.SetMethodCallHandler(nullptr);
  RemoveIcon();
  if (panel_) {
    if (GetParent(view_) == panel_) SetParent(view_, main_);
    DestroyWindow(panel_);
  }
}

void TrayPanel::AddIcon() {
  if (has_icon_ || !Shell_NotifyIconW(NIM_ADD, &icon_)) return;
  has_icon_ = true;
  icon_.uVersion = NOTIFYICON_VERSION_4;
  Shell_NotifyIconW(NIM_SETVERSION, &icon_);
}

void TrayPanel::RemoveIcon() {
  if (has_icon_) Shell_NotifyIconW(NIM_DELETE, &icon_);
  has_icon_ = false;
}

bool TrayPanel::HandleHostMessage(UINT message, WPARAM wparam, LPARAM lparam) {
  if (message == WM_SIZE) {
    if (wparam == SIZE_MINIMIZED) {
      AddIcon();
    } else if (wparam == SIZE_RESTORED || wparam == SIZE_MAXIMIZED) {
      if (compact_ && !IsWindowEnabled(panel_)) {
        PostMessage(main_, WM_SYSCOMMAND, SC_MINIMIZE, 0);
        SetForegroundWindow(GetLastActivePopup(panel_));
        return false;
      }
      Reattach();
      RemoveIcon();
    }
  } else if (message == taskbar_created_) {
    has_icon_ = false;
    if (IsIconic(main_)) AddIcon();
  } else if (message == kTrayCallback) {
    switch (LOWORD(lparam)) {
      case NIN_SELECT:
      case NIN_KEYSELECT:
        Toggle();
        break;
      case WM_CONTEXTMENU:
        ContextMenu();
        break;
    }
    return true;
  }
  return false;
}

RECT TrayPanel::IconRect() const {
  NOTIFYICONIDENTIFIER id{};
  id.cbSize = sizeof(id);
  id.hWnd = main_;
  id.uID = icon_.uID;
  RECT rect{};
  if (FAILED(Shell_NotifyIconGetRect(&id, &rect))) {
    POINT cursor{};
    GetCursorPos(&cursor);
    rect = {cursor.x, cursor.y, cursor.x + 1, cursor.y + 1};
  }
  return rect;
}

void TrayPanel::Position() {
  RECT icon = IconRect();
  HMONITOR display = MonitorFromRect(&icon, MONITOR_DEFAULTTONEAREST);
  MONITORINFO info{};
  info.cbSize = sizeof(info);
  if (!GetMonitorInfo(display, &info)) return;
  const RECT& work = info.rcWork;
  const int dpi = static_cast<int>(FlutterDesktopGetDpiForMonitor(display));
  SIZE size{std::min<LONG>(MulDiv(452, dpi, 96), work.right - work.left),
            std::min<LONG>(MulDiv(600, dpi, 96), work.bottom - work.top)};
  POINT anchor{(icon.left + icon.right) / 2, icon.top};
  RECT rect{};
  if (!CalculatePopupWindowPosition(
          &anchor, &size, TPM_CENTERALIGN | TPM_BOTTOMALIGN | TPM_VERTICAL | TPM_WORKAREA,
          &icon, &rect)) {
    rect.left = std::clamp(anchor.x - size.cx / 2, work.left, work.right - size.cx);
    rect.top = std::clamp(anchor.y - size.cy, work.top, work.bottom - size.cy);
  }
  SetWindowPos(panel_, HWND_TOPMOST, rect.left, rect.top, size.cx, size.cy, SWP_NOACTIVATE);
}

void TrayPanel::Toggle() {
  if (IsWindowVisible(panel_)) {
    Dismiss();
    return;
  }
  if (!panel_) {
    WNDCLASSW cls{};
    cls.lpfnWndProc = PanelProc;
    cls.hInstance = GetModuleHandle(nullptr);
    cls.lpszClassName = kPanelClass;
    cls.hCursor = LoadCursor(nullptr, IDC_ARROW);
    cls.style = CS_DROPSHADOW;
    if (!RegisterClassW(&cls) && GetLastError() != ERROR_CLASS_ALREADY_EXISTS) return;
    panel_ = CreateWindowExW(WS_EX_TOOLWINDOW, kPanelClass, L"Easy MAM AI",
                             WS_POPUP | WS_BORDER | WS_CLIPCHILDREN, 0, 0, 0, 0, nullptr,
                             nullptr, cls.hInstance, this);
    if (!panel_) return;
  }
  if (!compact_) {
    if (!SetParent(view_, panel_)) return;
    compact_ = true;
    channel_.InvokeMethod("modeChanged", std::make_unique<EncodableValue>(true));
  }
  Position();
  RECT client{};
  GetClientRect(panel_, &client);
  MoveWindow(view_, 0, 0, client.right, client.bottom, TRUE);
  ShowWindow(panel_, SW_SHOW);
  SetForegroundWindow(panel_);
  SetFocus(view_);
  controller_->ForceRedraw();
}

void TrayPanel::Dismiss() {
  if (panel_ && IsWindowEnabled(panel_)) ShowWindow(panel_, SW_HIDE);
}

void TrayPanel::Reattach() {
  if (!compact_) return;
  compact_ = false;
  ShowWindow(panel_, SW_HIDE);
  SetParent(view_, main_);
  channel_.InvokeMethod("modeChanged", std::make_unique<EncodableValue>(false));
}

void TrayPanel::Restore() {
  if (panel_ && !IsWindowEnabled(panel_)) {
    SetForegroundWindow(GetLastActivePopup(panel_));
    return;
  }
  ShowWindow(main_, SW_RESTORE);
  SetForegroundWindow(main_);
  SetFocus(view_);
}

void TrayPanel::ContextMenu() {
  HMENU menu = CreatePopupMenu();
  if (!menu) return;
  AppendMenuW(menu, MF_STRING, 1, L"Open compact panel");
  AppendMenuW(menu, MF_STRING, 2, L"Open main window");
  AppendMenuW(menu, MF_SEPARATOR, 0, nullptr);
  AppendMenuW(menu, MF_STRING, 3, L"Quit Easy MAM AI");
  RECT rect = IconRect();
  SetForegroundWindow(main_);
  const auto command = TrackPopupMenu(menu, TPM_RETURNCMD | TPM_RIGHTBUTTON, rect.left,
                                      rect.top, 0, main_, nullptr);
  DestroyMenu(menu);
  PostMessage(main_, WM_NULL, 0, 0);
  if (command == 1 && !IsWindowVisible(panel_)) Toggle();
  if (command == 2) Restore();
  if (command == 3) PostMessage(main_, WM_CLOSE, 0, 0);
}

LRESULT CALLBACK TrayPanel::PanelProc(HWND hwnd, UINT message, WPARAM wparam, LPARAM lparam) {
  if (message == WM_NCCREATE) {
    auto params = reinterpret_cast<CREATESTRUCT*>(lparam);
    SetWindowLongPtr(hwnd, GWLP_USERDATA, reinterpret_cast<LONG_PTR>(params->lpCreateParams));
  }
  auto self = reinterpret_cast<TrayPanel*>(GetWindowLongPtr(hwnd, GWLP_USERDATA));
  if (!self) return DefWindowProc(hwnd, message, wparam, lparam);
  // Alt+F4 dismisses the flyout. Only the main window should ask Flutter to quit.
  if (message == WM_CLOSE) {
    self->Dismiss();
    return 0;
  }
  if (auto result =
          self->controller_->HandleTopLevelWindowProc(hwnd, message, wparam, lparam))
    return *result;
  switch (message) {
    case WM_SIZE:
      if (self->compact_) MoveWindow(self->view_, 0, 0, LOWORD(lparam), HIWORD(lparam), TRUE);
      break;
    case WM_SETFOCUS:
      if (self->compact_) SetFocus(self->view_);
      break;
    case WM_ACTIVATEAPP:
      if (!wparam && IsWindowEnabled(hwnd)) {
        POINT cursor{};
        GetCursorPos(&cursor);
        const RECT icon = self->IconRect();
        if (!PtInRect(&icon, cursor)) self->Dismiss();
      }
      break;
    case WM_DPICHANGED:
    case WM_DISPLAYCHANGE:
    case WM_SETTINGCHANGE:
      if (self->compact_ && self->panel_) self->Position();
      break;
  }
  return DefWindowProc(hwnd, message, wparam, lparam);
}
