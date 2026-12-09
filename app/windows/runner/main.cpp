#include <flutter/dart_project.h>
#include <flutter/flutter_view_controller.h>
#include <windows.h>

#include <algorithm>

#include "cloud_sync_root.h"
#include "flutter_window.h"
#include "url_scheme.h"
#include "utils.h"

int APIENTRY wWinMain(_In_ HINSTANCE instance, _In_opt_ HINSTANCE prev,
                      _In_ wchar_t *command_line, _In_ int show_command) {
  // Started by the browser with easymam://… (a sign-in returning): hand the
  // address to the Easy MAM already running instead of opening a second one.
  if (auto url = UrlArgument(); url && ForwardUrlToRunningApp(*url)) {
    return EXIT_SUCCESS;
  }

  // Attach to console when present (e.g., 'flutter run') or create a
  // new console when running with a debugger.
  if (!::AttachConsole(ATTACH_PARENT_PROCESS) && ::IsDebuggerPresent()) {
    CreateAndAttachConsole();
  }

  // Initialize COM, so that it is available for use in the library and/or
  // plugins.
  ::CoInitializeEx(nullptr, COINIT_APARTMENTTHREADED);

  flutter::DartProject project(L"data");

  std::vector<std::string> command_line_arguments =
      GetCommandLineArguments();

  // Run by the uninstaller: remove the Easy MAM folder from File Explorer and the
  // easymam:// registration, no window.
  if (std::find(command_line_arguments.begin(), command_line_arguments.end(),
                "--uninstall-cleanup") != command_line_arguments.end()) {
    RemoveCloudSyncRootForUninstall();
    UnregisterUrlScheme();
    ::CoUninitialize();
    return EXIT_SUCCESS;
  }

  project.set_dart_entrypoint_arguments(std::move(command_line_arguments));

  RegisterUrlScheme();

  FlutterWindow window(project);
  Win32Window::Point origin(10, 10);
  Win32Window::Size size(1088, 920);
  if (!window.Create(L"Easy MAM", origin, size)) {
    return EXIT_FAILURE;
  }
  window.SetQuitOnClose(true);

  ::MSG msg;
  while (::GetMessage(&msg, nullptr, 0, 0)) {
    ::TranslateMessage(&msg);
    ::DispatchMessage(&msg);
  }

  ::CoUninitialize();
  return EXIT_SUCCESS;
}
