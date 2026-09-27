#pragma once

#include <cstdint>

namespace emai {

// Give freed heap memory back to the operating system. Allocators keep freed
// blocks for reuse, so a process looks "full" after a large job even though
// nothing leaked (glibc malloc_trim, macOS zone pressure relief, Windows _heapmin).
void release_free_heap();

// Resident memory of this process in bytes (0 when unknown).
int64_t process_resident_bytes();

// Installed physical memory in bytes (0 when unknown).
int64_t physical_memory_bytes();

}  // namespace emai
