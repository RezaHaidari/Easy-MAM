#ifndef RUNNER_CLOUD_FUSE_H_
#define RUNNER_CLOUD_FUSE_H_

#include <flutter_linux/flutter_linux.h>

// "Easy MAM" on Linux: a FUSE drive at ~/Easy MAM whose folders list from the cloud and whose
// files download when opened; files added or changed there upload, and renames, moves and
// deletes reach the cloud. The app's Dart side (lib/features/cloud/cloud_sync_host.dart)
// answers every question over the `easymam/syncroot` channel. Built when FUSE 3 is present
// (libfuse3-dev); without it the folder is reported unavailable.
void cloud_fuse_register(FlBinaryMessenger* messenger);

// Unmounts (the app is closing).
void cloud_fuse_stop();

#endif  // RUNNER_CLOUD_FUSE_H_
