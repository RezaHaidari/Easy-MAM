#ifndef RUNNER_URL_SCHEME_H_
#define RUNNER_URL_SCHEME_H_

#include <flutter/binary_messenger.h>
#include <windows.h>

#include <optional>
#include <string>

// The app's own address, easymam://, where the browser returns a sign-in
// (easymam://auth/callback?code=…, see lib/features/cloud/cloud_sign_in.dart).
// Windows starts a second easy_mam.exe with the address; that one passes it to the
// running app, which hands it to Dart as `authCallback` on the `easymam/platform` channel.

// Points easymam:// at this executable for the current user (run at every start, so a
// moved or unzipped copy works too).
void RegisterUrlScheme();

// Removes that registration (the uninstaller runs `easy_mam.exe --uninstall-cleanup`).
void UnregisterUrlScheme();

// The easymam:// address this process was started with, if any.
std::optional<std::wstring> UrlArgument();

// Gives [url] to the Easy MAM window already running; false when there is none.
bool ForwardUrlToRunningApp(const std::wstring& url);

// Sets up the channel addresses are delivered on.
void RegisterUrlChannel(flutter::BinaryMessenger* messenger);

// Delivers an address another easy_mam.exe forwarded; true when [message] was one.
bool HandleUrlMessage(UINT message, WPARAM wparam, LPARAM lparam);

#endif  // RUNNER_URL_SCHEME_H_
