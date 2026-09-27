#pragma once

#include <cstdint>

namespace emai {

// Give freed heap memory back to the operating system. Allocators keep freed
// blocks for reuse, so a process looks "full" after a large job even though
// nothing leaked (glibc malloc_trim, macOS zone pressure relief, Windows _heapmin).
void release_free_heap();

// Resident memory of this process in bytes (0 when unknown).
int64_t process_resident_bytes();

// Highest resident memory of this process so far, in bytes (0 when unknown).
int64_t process_peak_resident_bytes();

// Installed physical memory in bytes (0 when unknown).
int64_t physical_memory_bytes();

// Cores worth running compute threads on: the performance cores on Apple
// Silicon (efficiency cores slow a parallel job down to their pace), else all
// hardware threads. At least 1.
int compute_threads();

}  // namespace emai
