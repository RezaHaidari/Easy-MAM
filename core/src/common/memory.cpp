#include "common/memory.h"

#if defined(_WIN32)
#ifndef NOMINMAX
#define NOMINMAX
#endif
#include <windows.h>
// psapi after windows.h
#include <malloc.h>
#include <psapi.h>

#include <thread>
#elif defined(__APPLE__)
#include <sys/resource.h>

#include <thread>

#if defined(EMAI_IOS)
#include <os/proc.h>
#endif
#include <mach/mach.h>
#include <malloc/malloc.h>
#include <sys/sysctl.h>
#else
#include <sys/resource.h>
#include <unistd.h>

#include <cstdio>
#include <thread>
#if defined(__GLIBC__)
#include <malloc.h>
#endif
#endif

namespace emai {

void release_free_heap() {
#if defined(_WIN32)
    _heapmin();
#elif defined(__APPLE__)
    malloc_zone_pressure_relief(nullptr, 0);
#elif defined(__GLIBC__)
    malloc_trim(0);
#endif
}

int64_t process_resident_bytes() {
#if defined(_WIN32)
    PROCESS_MEMORY_COUNTERS pmc{};
    if (GetProcessMemoryInfo(GetCurrentProcess(), &pmc, sizeof(pmc))) return static_cast<int64_t>(pmc.WorkingSetSize);
    return 0;
#elif defined(__APPLE__) && defined(EMAI_IOS)
    task_vm_info_data_t vm{};
    mach_msg_type_number_t count = TASK_VM_INFO_COUNT;
    if (task_info(mach_task_self(), TASK_VM_INFO, reinterpret_cast<task_info_t>(&vm), &count) == KERN_SUCCESS) {
        return static_cast<int64_t>(vm.phys_footprint);
    }
    return 0;
#elif defined(__APPLE__)
    mach_task_basic_info info{};
    mach_msg_type_number_t count = MACH_TASK_BASIC_INFO_COUNT;
    if (task_info(mach_task_self(), MACH_TASK_BASIC_INFO, reinterpret_cast<task_info_t>(&info), &count) == KERN_SUCCESS) {
        return static_cast<int64_t>(info.resident_size);
    }
    return 0;
#else
    FILE* f = std::fopen("/proc/self/statm", "r");
    if (!f) return 0;
    long pages = 0, resident = 0;
    const int n = std::fscanf(f, "%ld %ld", &pages, &resident);
    std::fclose(f);
    return n == 2 ? static_cast<int64_t>(resident) * sysconf(_SC_PAGESIZE) : 0;
#endif
}

int64_t process_peak_resident_bytes() {
#if defined(_WIN32)
    PROCESS_MEMORY_COUNTERS pmc{};
    if (GetProcessMemoryInfo(GetCurrentProcess(), &pmc, sizeof(pmc))) return static_cast<int64_t>(pmc.PeakWorkingSetSize);
    return 0;
#else
    rusage usage{};
    if (getrusage(RUSAGE_SELF, &usage) != 0) return 0;
#if defined(__APPLE__)
    return static_cast<int64_t>(usage.ru_maxrss);  // bytes on macOS
#else
    return static_cast<int64_t>(usage.ru_maxrss) * 1024;  // kilobytes on Linux
#endif
#endif
}

int64_t available_memory_bytes() {
#if defined(EMAI_IOS)
    return static_cast<int64_t>(os_proc_available_memory());
#else
    return -1;
#endif
}

int64_t physical_memory_bytes() {
#if defined(EMAI_IOS)
    const int64_t available = available_memory_bytes();
    return available > 0 ? process_resident_bytes() + available : device_memory_bytes();
#else
    return device_memory_bytes();
#endif
}

int64_t device_memory_bytes() {
#if defined(_WIN32)
    MEMORYSTATUSEX st{};
    st.dwLength = sizeof(st);
    return GlobalMemoryStatusEx(&st) ? static_cast<int64_t>(st.ullTotalPhys) : 0;
#elif defined(__APPLE__)
    int64_t bytes = 0;
    size_t len = sizeof(bytes);
    return sysctlbyname("hw.memsize", &bytes, &len, nullptr, 0) == 0 ? bytes : 0;
#else
    const long pages = sysconf(_SC_PHYS_PAGES), size = sysconf(_SC_PAGESIZE);
    return pages > 0 && size > 0 ? static_cast<int64_t>(pages) * size : 0;
#endif
}

int compute_threads() {
#if defined(__APPLE__)
    int perf = 0;
    size_t len = sizeof(perf);
    if (sysctlbyname("hw.perflevel0.physicalcpu", &perf, &len, nullptr, 0) == 0 && perf > 0) return perf;
#endif
    const unsigned n = std::thread::hardware_concurrency();
    return n > 0 ? static_cast<int>(n) : 1;
}

}  // namespace emai
