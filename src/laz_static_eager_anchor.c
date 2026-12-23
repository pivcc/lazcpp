/* Force-link escape hatch for lazcpp::sdk_static (B-21).
 * NOT pulled into normal on-demand builds; linked ONLY when the user passes
 *   MSVC x64: /INCLUDE:laz_reg_all
 *   MSVC x86: /INCLUDE:_laz_reg_all@0
 *   Linux/MinGW x64: -Wl,-u,laz_reg_all   (MinGW x86: -Wl,-u,_laz_reg_all@0)
 *   macOS: -Wl,-u,_laz_reg_all
 * Automatically queues laz_reg_all_impl() before main() so un-scanned .lfm files
 * load all built classes without any manual C++ registration calls. */
#include <stdint.h>
#include <stddef.h>

#if defined(_WIN32)
#  define LAZ_Q_CALL __stdcall
#else
#  define LAZ_Q_CALL
#endif

typedef void (LAZ_Q_CALL *LazStaticRegFn)(void);
typedef struct LazStaticRegNode {
    LazStaticRegFn fn;
    struct LazStaticRegNode *next;
    volatile int32_t queued;
} LazStaticRegNode;

extern void LAZ_Q_CALL laz_static_queue_reg(LazStaticRegNode *node);
extern void LAZ_Q_CALL laz_reg_all_impl(void);

static LazStaticRegNode g_laz_eager_all_node = { &laz_reg_all_impl, NULL, 0 };

#if defined(_MSC_VER)
#  pragma section(".CRT$XCU", read)
static void __cdecl laz_eager_all_ctor(void) {
    laz_static_queue_reg(&g_laz_eager_all_node);
}
__declspec(allocate(".CRT$XCU"))
static void (__cdecl * const g_laz_eager_all_ctor_ptr)(void) = laz_eager_all_ctor;
#else
__attribute__((constructor, used))
static void laz_eager_all_ctor(void) {
    laz_static_queue_reg(&g_laz_eager_all_node);
}
#endif

void LAZ_Q_CALL laz_reg_all(void) {
#if defined(_MSC_VER)
    volatile uintptr_t keep = (volatile uintptr_t)g_laz_eager_all_ctor_ptr;
    (void)keep;
#else
    volatile uintptr_t keep = (volatile uintptr_t)&laz_eager_all_ctor;
    (void)keep;
#endif
    laz_reg_all_impl();
}
