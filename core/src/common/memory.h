#pragma once

#include <cstdint>

namespace emai {

// Give freed heap memory back to the operating system. Allocators keep freed
// blocks for reuse, so a process looks "full" after a large job even though
// nothing leaked (glibc malloc_trim, macOS zone pressure relief, Windows _heapmin).
void release_free_heap();

// Resident memory of this process in bytes (0 when unknown). On iOS this is the
// physical footprint, the figure the system terminates apps by.
int64_t process_resident_bytes();

// Highest resident memory of this process so far, in bytes (0 when unknown).
int64_t process_peak_resident_bytes();

// Memory this process may use, in bytes (0 when unknown): the installed memory on
// desktops; on iOS the per-app limit (footprint + what the system still allows),
// which is well below the installed memory and depends on the app's entitlements.
int64_t physical_memory_bytes();

// Installed memory of the device in bytes (0 when unknown), whatever the app may use.
int64_t device_memory_bytes();

// More memory the system allows this process right now, in bytes; -1 where the
// system has no per-app limit (desktops).
int64_t available_memory_bytes();

// True where the system enforces a per-app memory limit (iOS).
constexpr bool app_memory_limited() {
#if defined(EMAI_IOS)  // set by CMake for iOS builds
    return true;
#else
    return false;
#endif
}

// Cores worth running compute threads on: the performance cores on Apple
// Silicon (efficiency cores slow a parallel job down to their pace), else all
// hardware threads. At least 1.
int compute_threads();

}  // namespace emai
