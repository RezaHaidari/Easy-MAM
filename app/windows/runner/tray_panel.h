#ifndef RUNNER_TRAY_PANEL_H_
#define RUNNER_TRAY_PANEL_H_

#include <flutter/encodable_value.h>
#include <flutter/flutter_view_controller.h>
#include <flutter/method_channel.h>
#include <windows.h>
#include <shellapi.h>

// Hosts the running Flutter view while the normal window stays minimized.
class TrayPanel {
 public:
  TrayPanel(HWND main, flutter::FlutterViewController* controller);
  ~TrayPanel();
  bool HandleHostMessage(UINT message, WPARAM wparam, LPARAM lparam);

 private:
  static LRESULT CALLBACK PanelProc(HWND window, UINT message, WPARAM wparam, LPARAM lparam);
  void AddIcon();
  void RemoveIcon();
  void Toggle();
  void Dismiss();
  void Restore();
  void Reattach();
  void Position();
  void ContextMenu();
  RECT IconRect() const;

  HWND main_;
  HWND view_;
  HWND panel_ = nullptr;
  flutter::FlutterViewController* controller_;
  flutter::MethodChannel<flutter::EncodableValue> channel_;
  NOTIFYICONDATAW icon_{};
  UINT taskbar_created_;
  bool has_icon_ = false;
  bool compact_ = false;
};

#endif  // RUNNER_TRAY_PANEL_H_
