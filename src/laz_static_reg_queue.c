/* Pure C deferred static-registration queue compiled ONLY into lazcpp_static.lib/.a.
 * Zero C++ static initialization order fiasco (all globals live in zero-initialized .bss),
 * cycle-safe atomic queued flag, and immediate invoke if already drained.
 * Never exported from dynamic/import/embedded builds (140 frozen C ABI v1 exports untouched). */
#include <stdint.h>
#include <stddef.h>

#if defined(_WIN32)
#  ifndef WIN32_LEAN_AND_MEAN
#    define WIN32_LEAN_AND_MEAN
#  endif
#  include <windows.h>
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

static LazStaticRegNode *g_laz_reg_head = NULL;
static volatile int32_t g_laz_reg_drained = 0;

void LAZ_Q_CALL laz_static_queue_reg(LazStaticRegNode *node) {
    if (!node || !node->fn) {
        return;
    }
#if defined(_WIN32)
    /* Guard against duplicate push or recursive cycle. */
    if (InterlockedExchange((volatile LONG *)&node->queued, 1) != 0) {
        return;
    }
    if (InterlockedCompareExchange((volatile LONG *)&g_laz_reg_drained, 0, 0) != 0) {
        node->fn();
        return;
    }
    for (;;) {
        LazStaticRegNode *cur = (LazStaticRegNode *)InterlockedCompareExchangePointer(
            (PVOID volatile *)&g_laz_reg_head, NULL, NULL);
        node->next = cur;
        if (InterlockedCompareExchangePointer(
                (PVOID volatile *)&g_laz_reg_head, node, cur) == cur) {
            break;
        }
    }
    /* Close race where drain flipped g_laz_reg_drained concurrently with our push. */
    if (InterlockedCompareExchange((volatile LONG *)&g_laz_reg_drained, 0, 0) != 0) {
        LazStaticRegNode *batch = (LazStaticRegNode *)InterlockedExchangePointer(
            (PVOID volatile *)&g_laz_reg_head, NULL);
        while (batch) {
            LazStaticRegNode *nxt = batch->next;
            batch->next = NULL;
            if (batch->fn) {
                batch->fn();
            }
            batch = nxt;
        }
    }
#else
    if (__atomic_exchange_n(&node->queued, 1, __ATOMIC_SEQ_CST) != 0) {
        return;
    }
    if (__atomic_load_n(&g_laz_reg_drained, __ATOMIC_SEQ_CST) != 0) {
        node->fn();
        return;
    }
    LazStaticRegNode *cur = __atomic_load_n(&g_laz_reg_head, __ATOMIC_SEQ_CST);
    do {
        node->next = cur;
    } while (!__atomic_compare_exchange_n(
        &g_laz_reg_head, &cur, node, 0, __ATOMIC_SEQ_CST, __ATOMIC_SEQ_CST));
    if (__atomic_load_n(&g_laz_reg_drained, __ATOMIC_SEQ_CST) != 0) {
        LazStaticRegNode *batch = __atomic_exchange_n(&g_laz_reg_head, NULL, __ATOMIC_SEQ_CST);
        while (batch) {
            LazStaticRegNode *nxt = batch->next;
            batch->next = NULL;
            if (batch->fn) {
                batch->fn();
            }
            batch = nxt;
        }
    }
#endif
}

void LAZ_Q_CALL laz_static_drain_reg(void) {
#if defined(_WIN32)
    InterlockedExchange((volatile LONG *)&g_laz_reg_drained, 1);
    for (;;) {
        LazStaticRegNode *batch = (LazStaticRegNode *)InterlockedExchangePointer(
            (PVOID volatile *)&g_laz_reg_head, NULL);
        if (!batch) {
            break;
        }
        while (batch) {
            LazStaticRegNode *nxt = batch->next;
            batch->next = NULL;
            if (batch->fn) {
                batch->fn();
            }
            batch = nxt;
        }
    }
#else
    __atomic_store_n(&g_laz_reg_drained, 1, __ATOMIC_SEQ_CST);
    for (;;) {
        LazStaticRegNode *batch = __atomic_exchange_n(&g_laz_reg_head, NULL, __ATOMIC_SEQ_CST);
        if (!batch) {
            break;
        }
        while (batch) {
            LazStaticRegNode *nxt = batch->next;
            batch->next = NULL;
            if (batch->fn) {
                batch->fn();
            }
            batch = nxt;
        }
    }
#endif
}
