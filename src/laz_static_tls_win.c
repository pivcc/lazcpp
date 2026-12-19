/* Zero-CRT single-instance PE TLS callback forwarder compiled into lazcpp_static.lib.
 * Deduplicates .CRT$XLB registration across unlimited C/C++ translation units and
 * works identically with MSVC link.exe, LLVM lld-link, and MinGW-w64 ld. */
#ifndef WIN32_LEAN_AND_MEAN
#define WIN32_LEAN_AND_MEAN
#endif
#include <windows.h>

extern void __stdcall laz_fpc_static_dllmain(ULONG_PTR hinst, DWORD reason, void *reserved);

volatile LONG lazcpp_static_fpc_ready = 0;

static void NTAPI lazcpp_fpc_tls_forward(PVOID hinst, DWORD reason, PVOID reserved) {
    (void)hinst;
    if (InterlockedCompareExchange(&lazcpp_static_fpc_ready, 0, 0) == 0) return;
    if (reason == DLL_THREAD_ATTACH || reason == DLL_THREAD_DETACH) {
        laz_fpc_static_dllmain((ULONG_PTR)GetModuleHandleW(NULL), reason, reserved);
    }
}

#if defined(_MSC_VER)
#  pragma const_seg(".CRT$XLB")
const PIMAGE_TLS_CALLBACK lazcpp_fpc_tls_cb = lazcpp_fpc_tls_forward;
#  pragma const_seg()
#else
__attribute__((section(".CRT$XLB"), used))
const PIMAGE_TLS_CALLBACK lazcpp_fpc_tls_cb = lazcpp_fpc_tls_forward;
#endif
