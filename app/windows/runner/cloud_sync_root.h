#ifndef RUNNER_CLOUD_SYNC_ROOT_H_
#define RUNNER_CLOUD_SYNC_ROOT_H_

#include <flutter/binary_messenger.h>
#include <windows.h>

// "Easy MAM" in File Explorer, like OneDrive: a Cloud Files sync root at
// %USERPROFILE%\Easy MAM whose folders and files are placeholders made as they are
// browsed and filled when opened. The app's Dart side (lib/features/cloud/cloud_sync_host.dart)
// answers every question over the `easymam/syncroot` channel; this file only speaks to Windows.

// Sets up the channel; [window] receives the messages that bring work to the platform thread.
void RegisterCloudSyncRoot(flutter::BinaryMessenger* messenger, HWND window);

// Runs work posted from Cloud Files callbacks; true when [message] was one.
bool HandleCloudSyncRootMessage(UINT message, WPARAM wparam, LPARAM lparam);

// Disconnects (the app is closing; the folder stays, and reconnects at the next launch).
void StopCloudSyncRoot();

// Removes the folder and its Explorer sidebar entry (the uninstaller runs
// `easy_mam.exe --uninstall-cleanup`).
void RemoveCloudSyncRootForUninstall();

#endif  // RUNNER_CLOUD_SYNC_ROOT_H_
