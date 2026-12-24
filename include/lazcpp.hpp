#ifndef LAZCPP_HPP
#define LAZCPP_HPP

#include "lazcpp.h"

#if (defined(LAZCPP_USE_EMBEDDED) + defined(LAZCPP_USE_IMPORT_LIB) + defined(LAZCPP_USE_STATIC)) > 1
#  error "LAZCPP_USE_EMBEDDED, LAZCPP_USE_IMPORT_LIB, and LAZCPP_USE_STATIC are mutually exclusive"
#endif

#ifdef LAZCPP_USE_EMBEDDED
#  include "lazcpp_embedded.hpp"
#endif

#ifdef LAZCPP_USE_STATIC
#  include "lazcpp/static_reg.hpp"
#  ifdef _WIN32
extern "C" {
extern volatile long lazcpp_static_fpc_ready;
void __stdcall laz_fpc_static_dllmain(uintptr_t hinst, uint32_t reason, void *reserved);
}
#    if defined(_MSC_VER)
#      if defined(_WIN64)
#        pragma comment(linker, "/INCLUDE:_tls_used")
#        pragma comment(linker, "/INCLUDE:lazcpp_fpc_tls_cb")
#      else
#        pragma comment(linker, "/INCLUDE:__tls_used")
#        pragma comment(linker, "/INCLUDE:_lazcpp_fpc_tls_cb")
#      endif
#    endif
#  elif defined(__APPLE__)
extern "C" {
void laz_static_init(void);
int laz_static_was_auto_inited(void);
void laz_static_fini(void);
}
#  else
extern "C" {
extern char **environ;
void FPC_SHARED_LIB_START(int argc, char **argv, char **envp);
void FPC_LIB_EXIT(void);
}
#  endif
#endif

#ifdef _WIN32
#  ifndef WIN32_LEAN_AND_MEAN
#    define WIN32_LEAN_AND_MEAN
#  endif
#  ifndef NOMINMAX
#    define NOMINMAX
#  endif
#  include <windows.h>
#else
#  include <dlfcn.h>
#endif

#include <atomic>
#include <cctype>
#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <exception>
#include <functional>
#include <memory>
#include <mutex>
#include <stdexcept>
#include <string>
#include <type_traits>
#include <unordered_map>
#include <utility>
#include <vector>

#if defined(__cplusplus) && (__cplusplus >= 201703L || (defined(_MSVC_LANG) && _MSVC_LANG >= 201703L))
#  define LAZ_NODISCARD [[nodiscard]]
#else
#  define LAZ_NODISCARD
#endif

namespace laz {

inline uint32_t colorRgb(uint8_t r, uint8_t g, uint8_t b) noexcept {
    return static_cast<uint32_t>(r) |
           (static_cast<uint32_t>(g) << 8) |
           (static_cast<uint32_t>(b) << 16);
}

constexpr uint32_t kColorBlack   = 0x000000u;
constexpr uint32_t kColorWhite   = 0xFFFFFFu;
constexpr uint32_t kColorRed     = 0x0000FFu;
constexpr uint32_t kColorGreen   = 0x008000u;
constexpr uint32_t kColorBlue    = 0xFF0000u;
constexpr uint32_t kColorGray    = 0x808080u;
constexpr uint32_t kColorBtnFace = 0x8000000Fu;

namespace detail {

static_assert(sizeof(LazVal) == 16, "LazVal ABI size must be 16 bytes on Win32 and Win64");

inline LazVal makeArgInt(int64_t x) noexcept { LazVal r{}; r.kind = LAZ_ARG_INT; r.v.i = x; return r; }
inline LazVal makeArgBool(bool x) noexcept { LazVal r{}; r.kind = LAZ_ARG_BOOL; r.v.i = x ? 1 : 0; return r; }
inline LazVal makeArgFloat(double x) noexcept { LazVal r{}; r.kind = LAZ_ARG_FLOAT; r.v.f = x; return r; }
inline LazVal makeArgStr(const char *x) noexcept { LazVal r{}; r.kind = LAZ_ARG_STR; r.v.s = x; return r; }
inline LazVal makeArgObj(LazHandle x) noexcept { LazVal r{}; r.kind = LAZ_ARG_OBJ; r.v.obj = x; return r; }

inline std::string copyStr(const char *s) {
    return s ? std::string(s) : std::string();
}

#ifdef _WIN32
// B-09: Load shared libraries via UTF-8 -> UTF-16 LoadLibraryW so non-ASCII/CJK paths work cleanly.
// Falls back to LoadLibraryA if UTF-8 decoding fails (e.g. legacy ANSI path) or LoadLibraryW fails.
inline HMODULE loadLibraryUtf8(const char *utf8Path) noexcept {
    if (!utf8Path || !*utf8Path) return nullptr;
    try {
        int wlen = MultiByteToWideChar(CP_UTF8, MB_ERR_INVALID_CHARS, utf8Path, -1, nullptr, 0);
        if (wlen > 0) {
            std::wstring wp(static_cast<size_t>(wlen), L'\0');
            if (MultiByteToWideChar(CP_UTF8, MB_ERR_INVALID_CHARS, utf8Path, -1, &wp[0], wlen) > 0) {
                HMODULE mod = LoadLibraryW(wp.c_str());
                if (mod) return mod;
            }
        }
    } catch (...) {
    }
    return LoadLibraryA(utf8Path);
}
#endif

struct RuntimeState {
    std::recursive_mutex mu;
#ifdef _WIN32
    HMODULE module = nullptr;
#else
    void *module = nullptr;
#endif
    bool ownsModule = false;
    bool initialized = false;
    std::atomic<uint64_t> generation{0};
    std::atomic<int64_t> activeCallbacks{0};
    std::unordered_map<std::string, void *> procCache;
    std::function<void(const std::exception &)> exceptionHandler;
    std::function<void(int32_t, const std::string &)> errorHandler;

    static RuntimeState &get() {
        // Intentionally heap-allocated (immortal) so earlier-constructed static
        // objects (e.g. Owned<Form> singletons) never hit heap-use-after-free
        // calling resolve("laz_free") after ~RuntimeState() during exit().
        static RuntimeState *st = new RuntimeState();
        return *st;
    }

    void *resolve(const char *name) {
        std::lock_guard<std::recursive_mutex> lock(mu);
        if (!initialized || !module) {
            throw std::runtime_error(std::string("laz::Runtime not initialized when resolving: ") + name);
        }
        auto it = procCache.find(name);
        if (it != procCache.end()) return it->second;
#ifdef _WIN32
        void *p = reinterpret_cast<void *>(GetProcAddress(module, name));
        if (!p) {
            throw std::runtime_error(std::string("lazcpp.dll export not found: ") + name);
        }
#elif defined(__APPLE__)
        dlerror();
        void *p = dlsym(module, name);
        if (!p) {
            const char *err = dlerror();
            throw std::runtime_error(std::string("liblazcpp.dylib export not found: ") + name +
                                     (err ? (std::string(" (") + err + ")") : ""));
        }
#else
        dlerror();
        void *p = dlsym(module, name);
        if (!p) {
            const char *err = dlerror();
            throw std::runtime_error(std::string("liblazcpp.so export not found: ") + name +
                                     (err ? (std::string(" (") + err + ")") : ""));
        }
#endif
        procCache.emplace(name, p);
        return p;
    }

    void reportException(const std::exception &ex) noexcept {
        std::function<void(const std::exception &)> handler;
        {
            std::lock_guard<std::recursive_mutex> lock(mu);
            handler = exceptionHandler;
        }
        if (handler) {
            try { handler(ex); } catch (...) {}
        }
    }

    void reportError(int32_t code, const std::string &context, const std::string &msg) {
        if (code == LAZ_OK) return;
        std::function<void(int32_t, const std::string &)> handler;
        {
            std::lock_guard<std::recursive_mutex> lock(mu);
            handler = errorHandler;
        }
        std::string full = context + ": " + (msg.empty() ? "error code " + std::to_string(code) : msg);
        if (handler) {
            try { handler(code, full); } catch (...) {}
        }
#ifdef LAZCPP_STRICT_RTTI
        throw std::runtime_error(full);
#endif
    }
};

#if defined(LAZCPP_USE_IMPORT_LIB) || defined(LAZCPP_USE_STATIC)
#  define LAZ_INVOKE0(fn) (::fn())
#  define LAZ_INVOKE(fn, ...) (::fn(__VA_ARGS__))
#else
#  define LAZ_DETAIL_RESOLVE(fn)                                                                    \
    ([]() -> decltype(&::fn) {                                                                      \
        static ::std::atomic<uint64_t> laz_gen_{0};                                                 \
        static ::std::atomic<void *> laz_fn_{nullptr};                                              \
        auto &laz_st_ = ::laz::detail::RuntimeState::get();                                         \
        uint64_t laz_cur_ = laz_st_.generation.load(::std::memory_order_acquire);                   \
        uint64_t laz_cached_gen_ = laz_gen_.load(::std::memory_order_acquire);                      \
        void *laz_p_ = laz_fn_.load(::std::memory_order_acquire);                                   \
        if (laz_cached_gen_ != laz_cur_ || !laz_p_) {                                               \
            laz_p_ = laz_st_.resolve(#fn);                                                          \
            laz_fn_.store(laz_p_, ::std::memory_order_release);                                     \
            laz_gen_.store(laz_cur_, ::std::memory_order_release);                                  \
        }                                                                                           \
        return reinterpret_cast<decltype(&::fn)>(laz_p_);                                           \
    }())
#  define LAZ_INVOKE0(fn) (LAZ_DETAIL_RESOLVE(fn)())
#  define LAZ_INVOKE(fn, ...) (LAZ_DETAIL_RESOLVE(fn)(__VA_ARGS__))
#endif

template <typename Fn>
struct CallbackBox {
    Fn fn;
    std::atomic<int32_t> refs{1};
    explicit CallbackBox(Fn &&f) : fn(std::move(f)) {
        RuntimeState::get().activeCallbacks.fetch_add(1, std::memory_order_relaxed);
    }
    ~CallbackBox() {
        RuntimeState::get().activeCallbacks.fetch_sub(1, std::memory_order_relaxed);
    }
    struct Guard {
        CallbackBox *box;
        explicit Guard(CallbackBox *b) noexcept : box(b) {
            if (box) box->refs.fetch_add(1, std::memory_order_relaxed);
        }
        ~Guard() {
            if (box && box->refs.fetch_sub(1, std::memory_order_acq_rel) == 1) {
                delete box;
            }
        }
        Guard(const Guard &) = delete;
        Guard &operator=(const Guard &) = delete;
    };
    static void LAZ_CALL destroy(void *ud) {
        auto *b = static_cast<CallbackBox *>(ud);
        if (b && b->refs.fetch_sub(1, std::memory_order_acq_rel) == 1) {
            try { delete b; } catch (...) {}
        }
    }
};

inline void bindNotifyVoid(LazHandle obj, const char *eventName, std::function<void()> fn) {
    if (!fn) {
        LAZ_INVOKE(laz_on_notify, obj, eventName, nullptr, nullptr, nullptr);
        return;
    }
    using Box = CallbackBox<std::function<void()>>;
    struct Thunk {
        static void LAZ_CALL invoke(LazHandle, void *ud) {
            auto *b = static_cast<Box *>(ud);
            typename Box::Guard guard(b);
            try {
                b->fn();
            } catch (const std::exception &ex) {
                RuntimeState::get().reportException(ex);
            } catch (...) {
                RuntimeState::get().reportException(std::runtime_error("unknown C++ exception in callback"));
            }
        }
    };
    std::unique_ptr<Box> box(new Box(std::move(fn)));
    LAZ_INVOKE(laz_on_notify, obj, eventName, &Thunk::invoke, box.get(), &Box::destroy);
    box.release();
}

inline void bindNotifySender(LazHandle obj, const char *eventName, std::function<void(LazHandle)> fn) {
    if (!fn) {
        LAZ_INVOKE(laz_on_notify, obj, eventName, nullptr, nullptr, nullptr);
        return;
    }
    using Box = CallbackBox<std::function<void(LazHandle)>>;
    struct Thunk {
        static void LAZ_CALL invoke(LazHandle sender, void *ud) {
            auto *b = static_cast<Box *>(ud);
            typename Box::Guard guard(b);
            try {
                b->fn(sender);
            } catch (const std::exception &ex) {
                RuntimeState::get().reportException(ex);
            } catch (...) {
                RuntimeState::get().reportException(std::runtime_error("unknown C++ exception in callback"));
            }
        }
    };
    std::unique_ptr<Box> box(new Box(std::move(fn)));
    LAZ_INVOKE(laz_on_notify, obj, eventName, &Thunk::invoke, box.get(), &Box::destroy);
    box.release();
}

inline void setFontBoldProp(LazHandle obj, const char *stylePath, bool enable) {
    std::string s = copyStr(LAZ_INVOKE(laz_prop_get_str, obj, stylePath));
    size_t pos = s.find("fsBold");
    if (enable) {
        if (pos == std::string::npos) {
            if (s.empty() || s.back() != ']') {
                s = "[fsBold]";
            } else {
                std::string ins = (s.size() > 2) ? ",fsBold]" : "fsBold]";
                s.replace(s.size() - 1, 1, ins);
            }
            LAZ_INVOKE(laz_prop_set_str, obj, stylePath, s.c_str());
        }
    } else if (pos != std::string::npos) {
        size_t end = pos + 6;
        if (end < s.size() && s[end] == ',') ++end;
        else if (pos > 0 && s[pos - 1] == ',') --pos;
        s.erase(pos, end - pos);
        LAZ_INVOKE(laz_prop_set_str, obj, stylePath, s.c_str());
    }
}

} // namespace detail

// Thread-safe liveness token tied to any LCL TComponent's destructor via laz_watch_destroy.
// Pass to Runtime::postToUI(token, fn) to prevent dangling-handle UAF when windows close mid-flight.
class AliveToken {
public:
    AliveToken() noexcept = default;
    explicit AliveToken(std::shared_ptr<std::atomic<bool>> flag) noexcept : flag_(std::move(flag)) {}
    bool alive() const noexcept { return flag_ && flag_->load(std::memory_order_acquire); }
    explicit operator bool() const noexcept { return alive(); }

private:
    std::shared_ptr<std::atomic<bool>> flag_;
};

#if defined(LAZCPP_USE_STATIC)
namespace detail {
inline void ensureStaticFpcInitialized() {
    static std::once_flag once;
    std::call_once(once, []() {
#  ifdef _WIN32
        HMODULE hMod = GetModuleHandleW(nullptr);
        laz_fpc_static_dllmain(reinterpret_cast<uintptr_t>(hMod), DLL_PROCESS_ATTACH, nullptr);
        InterlockedExchange(&lazcpp_static_fpc_ready, 1);
        std::atexit([]() {
            if (!RuntimeState::get().initialized) {
                InterlockedExchange(&lazcpp_static_fpc_ready, 0);
                HMODULE hm = GetModuleHandleW(nullptr);
                laz_fpc_static_dllmain(reinterpret_cast<uintptr_t>(hm), DLL_PROCESS_DETACH, nullptr);
            }
        });
#  elif defined(__APPLE__)
        if (!laz_static_was_auto_inited()) {
            laz_static_init();
            std::atexit([]() {
                if (!RuntimeState::get().initialized) {
                    laz_static_fini();
                }
            });
        }
#  else
        static char arg0[] = "lazcpp";
        static char *dummyArgv[2] = { arg0, nullptr };
        FPC_SHARED_LIB_START(1, dummyArgv, environ);
        std::atexit([]() {
            if (!RuntimeState::get().initialized) {
                FPC_LIB_EXIT();
            }
        });
#  endif
    });
}
} // namespace detail
#endif

// ============================================================================
// Runtime & Cross-Thread UI Dispatch
// ============================================================================
class Runtime {
public:
    explicit Runtime(const char *dllPath = nullptr) {
        auto &st = detail::RuntimeState::get();
        std::lock_guard<std::recursive_mutex> lock(st.mu);
        if (st.initialized) {
            throw std::runtime_error("laz::Runtime is already active in this process");
        }
#if defined(LAZCPP_USE_STATIC)
        (void)dllPath;
        detail::ensureStaticFpcInitialized();
        laz_static_drain_reg();
        st.ownsModule = false;
#elif !defined(LAZCPP_USE_IMPORT_LIB)
#  ifdef LAZCPP_USE_EMBEDDED
        if (!dllPath || !*dllPath) {
            st.module = detail::embed::loadEmbeddedModule();
            st.ownsModule = true;
        } else {
#    ifdef _WIN32
            st.module = detail::loadLibraryUtf8(dllPath);
            if (!st.module) {
                throw std::runtime_error(std::string("Failed to load ") + dllPath);
            }
            st.ownsModule = true;
#    else
            int dlFlags = RTLD_NOW | RTLD_GLOBAL;
#      ifdef RTLD_NODELETE
            dlFlags |= RTLD_NODELETE;
#      endif
            st.module = dlopen(dllPath, dlFlags);
            if (!st.module) {
                const char *err = dlerror();
                throw std::runtime_error(std::string("Failed to load ") + dllPath +
                                         (err ? (std::string(": ") + err) : ""));
            }
            st.ownsModule = true;
#    endif
        }
#  elif defined(_WIN32)
        const char *target = (dllPath && *dllPath) ? dllPath : "lazcpp.dll";
        st.module = detail::loadLibraryUtf8(target);
        if (!st.module) {
            throw std::runtime_error(std::string("Failed to load ") + target);
        }
        st.ownsModule = true;
#  else
#    ifdef __APPLE__
        const char *defaultLib = "liblazcpp.dylib";
        const char *fallbackLib = "./liblazcpp.dylib";
#    else
        const char *defaultLib = "liblazcpp.so";
        const char *fallbackLib = "./liblazcpp.so";
#    endif
        const char *target = (dllPath && *dllPath) ? dllPath : defaultLib;
        int dlFlags = RTLD_NOW | RTLD_GLOBAL;
#    ifdef RTLD_NODELETE
        dlFlags |= RTLD_NODELETE;
#    endif
        st.module = dlopen(target, dlFlags);
        if (!st.module && (!dllPath || !*dllPath)) {
            st.module = dlopen(fallbackLib, dlFlags);
        }
        if (!st.module) {
            const char *err = dlerror();
            throw std::runtime_error(std::string("Failed to load ") + target +
                                     (err ? (std::string(": ") + err) : ""));
        }
        st.ownsModule = true;
#  endif
#else
        (void)dllPath;
        st.ownsModule = false;
#endif
        st.procCache.clear();
        st.initialized = true;
        st.generation.fetch_add(1, std::memory_order_release);

        try {
            uint32_t ver = LAZ_INVOKE0(laz_abi_version);
            if (ver != LAZ_ABI_VERSION) {
                throw std::runtime_error("lazcpp ABI version mismatch");
            }
            const LazAbiInfo *info = LAZ_INVOKE0(laz_get_abi_info);
            if (!info || info->struct_size < sizeof(LazAbiInfo) || info->pointer_size != sizeof(void *)) {
                throw std::runtime_error("lazcpp ABI layout mismatch");
            }
        } catch (...) {
            shutdownLocked(st);
            throw;
        }
    }

    ~Runtime() {
        auto &st = detail::RuntimeState::get();
        std::lock_guard<std::recursive_mutex> lock(st.mu);
        shutdownLocked(st);
    }

    Runtime(const Runtime &) = delete;
    Runtime &operator=(const Runtime &) = delete;

    uint32_t abiVersion() const { return LAZ_INVOKE0(laz_abi_version); }
    std::string versionString() const {
        const LazAbiInfo *info = LAZ_INVOKE0(laz_get_abi_info);
        return info && info->version_str ? std::string(info->version_str) : std::string();
    }
    int32_t lastErrorCode() const { return LAZ_INVOKE0(laz_last_error_code); }
    std::string lastErrorMessage() const { return detail::copyStr(LAZ_INVOKE0(laz_last_error_message)); }
    void clearError() const { LAZ_INVOKE0(laz_clear_error); }
    std::string exportRttiJson() const { return detail::copyStr(LAZ_INVOKE0(laz_export_rtti_json)); }

    static void setExceptionHandler(std::function<void(const std::exception &)> fn) {
        auto &st = detail::RuntimeState::get();
        std::lock_guard<std::recursive_mutex> lock(st.mu);
        st.exceptionHandler = std::move(fn);
    }

    // B-05: Optional diagnostic hook invoked when RTTI property/method calls return non-LAZ_OK.
    // Define LAZCPP_STRICT_RTTI to additionally throw std::runtime_error on RTTI/method failure.
    static void setErrorHandler(std::function<void(int32_t, const std::string &)> fn) {
        auto &st = detail::RuntimeState::get();
        std::lock_guard<std::recursive_mutex> lock(st.mu);
        st.errorHandler = std::move(fn);
    }

    static bool isUIThread() { return LAZ_INVOKE0(laz_is_ui_thread) != 0; }
    static int64_t activeCallbackCount() noexcept {
        return detail::RuntimeState::get().activeCallbacks.load(std::memory_order_relaxed);
    }

    template <typename Fn>
    static auto runOnUI(Fn &&fn) -> decltype(fn()) {
        using Ret = decltype(fn());
        return runOnUIImpl(std::forward<Fn>(fn), std::is_void<Ret>());
    }

    static bool postToUI(std::function<void()> fn) {
        if (!fn) return false;
        using Box = detail::CallbackBox<std::function<void()>>;
        struct Thunk {
            static void LAZ_CALL invoke(void *ud) {
                auto *b = static_cast<Box *>(ud);
                typename Box::Guard guard(b);
                try {
                    b->fn();
                } catch (const std::exception &ex) {
                    detail::RuntimeState::get().reportException(ex);
                } catch (...) {
                    detail::RuntimeState::get().reportException(
                        std::runtime_error("unknown C++ exception in postToUI callback"));
                }
            }
        };
        std::unique_ptr<Box> box(new Box(std::move(fn)));
        bool ok = (LAZ_INVOKE(laz_post_to_ui, &Thunk::invoke, box.get(), &Box::destroy) == LAZ_OK);
        box.release();
        return ok;
    }

    // Safe overload: skips execution on the UI thread if target component was destroyed while queued.
    static bool postToUI(const AliveToken &guard, std::function<void()> fn) {
        if (!fn || !guard.alive()) return false;
        return postToUI([guard, fn]() {
            if (guard.alive()) fn();
        });
    }

private:
    template <typename Fn>
    static void runOnUIImpl(Fn &&fn, std::true_type) {
        using FnObj = typename std::remove_reference<Fn>::type;
        struct Ctx {
            FnObj *fn;
            std::atomic<int> ready{0};
            std::atomic<int> done{0};
            std::exception_ptr ex;
            explicit Ctx(FnObj *f) noexcept : fn(f), ex(nullptr) {}
            static void LAZ_CALL invoke(void *ud) {
                auto *c = static_cast<Ctx *>(ud);
                (void)c->ready.load(std::memory_order_acquire);
                struct DoneGuard {
                    std::atomic<int> &flag;
                    explicit DoneGuard(std::atomic<int> &f) noexcept : flag(f) {}
                    ~DoneGuard() noexcept { flag.store(1, std::memory_order_release); }
                } guard{c->done};
                try { (*(c->fn))(); } catch (...) { c->ex = std::current_exception(); }
            }
        } ctx(&fn);
        ctx.ready.store(1, std::memory_order_release);
        int32_t rc = LAZ_INVOKE(laz_run_on_ui, &Ctx::invoke, &ctx);
        const bool didRun = (ctx.done.load(std::memory_order_acquire) != 0);
        if (didRun && ctx.ex) std::rethrow_exception(ctx.ex);
        if (rc != LAZ_OK) {
            std::string msg = detail::copyStr(LAZ_INVOKE0(laz_last_error_message));
            throw std::runtime_error(msg.empty() ? "laz_run_on_ui failed" : msg);
        }
    }

    template <typename Fn>
    static auto runOnUIImpl(Fn &&fn, std::false_type) -> decltype(fn()) {
        using Ret = decltype(fn());
        using FnObj = typename std::remove_reference<Fn>::type;
        struct Ctx {
            FnObj *fn;
            Ret value;
            std::atomic<int> ready{0};
            std::atomic<int> done{0};
            std::exception_ptr ex;
            explicit Ctx(FnObj *f) : fn(f), value(), ex(nullptr) {}
            static void LAZ_CALL invoke(void *ud) {
                auto *c = static_cast<Ctx *>(ud);
                (void)c->ready.load(std::memory_order_acquire);
                struct DoneGuard {
                    std::atomic<int> &flag;
                    explicit DoneGuard(std::atomic<int> &f) noexcept : flag(f) {}
                    ~DoneGuard() noexcept { flag.store(1, std::memory_order_release); }
                } guard{c->done};
                try { c->value = (*(c->fn))(); } catch (...) { c->ex = std::current_exception(); }
            }
        } ctx(&fn);
        ctx.ready.store(1, std::memory_order_release);
        int32_t rc = LAZ_INVOKE(laz_run_on_ui, &Ctx::invoke, &ctx);
        const bool didRun = (ctx.done.load(std::memory_order_acquire) != 0);
        if (didRun && ctx.ex) std::rethrow_exception(ctx.ex);
        if (rc != LAZ_OK) {
            std::string msg = detail::copyStr(LAZ_INVOKE0(laz_last_error_message));
            throw std::runtime_error(msg.empty() ? "laz_run_on_ui failed" : msg);
        }
        return std::move(ctx.value);
    }
    static void shutdownLocked(detail::RuntimeState &st) noexcept {
        if (!st.initialized) return;
#ifndef _WIN32
        // On Linux/macOS (especially Qt5/Qt6), free MainForm and tear down Qt6 WidgetSet
        // before main() returns so LCL destroys Qt objects while QThreadStorage is still alive.
        try {
            if (LazHandle mf = LAZ_INVOKE0(laz_app_main_form)) {
                LAZ_INVOKE(laz_free, mf);
            }
            LAZ_INVOKE(laz_prop_set_str, nullptr, "__laz_teardown", "1");
        } catch (...) {}
#endif
        st.initialized = false;
        st.procCache.clear();
        st.exceptionHandler = nullptr;
        st.errorHandler = nullptr;
        st.generation.fetch_add(1, std::memory_order_release);
#ifdef _WIN32
        if (st.ownsModule && st.module) {
            FreeLibrary(st.module);
        }
        st.module = nullptr;
#else
        // Keep POSIX GUI runtimes (Qt6/Qt5/GTK/Cocoa) mapped until process exit:
        // unloading libQt6Core/libgtk/AppKit via dlclose() before thread exit destroys
        // QThreadStorage / GType / ObjC runtime state prematurely and causes SIGSEGV.
        st.module = nullptr;
#endif
        st.ownsModule = false;
    }
};

// ============================================================================
// RAII Ownership Wrapper for Standalone Objects (e.g. Modal Forms)
// ============================================================================
template <typename Widget>
class Owned {
public:
    explicit Owned(LazHandle h = nullptr) noexcept : w_(h) {}
    ~Owned() { reset(); }
    Owned(const Owned &) = delete;
    Owned &operator=(const Owned &) = delete;
    Owned(Owned &&o) noexcept : w_(o.w_.raw()) { o.w_ = Widget(nullptr); }
    Owned &operator=(Owned &&o) noexcept {
        if (this != &o) {
            reset();
            w_ = o.w_;
            o.w_ = Widget(nullptr);
        }
        return *this;
    }

    void reset() noexcept {
        if (w_.raw()) {
            try { LAZ_INVOKE(laz_free, w_.raw()); } catch (...) {}
            w_ = Widget(nullptr);
        }
    }

    Widget *operator->() noexcept { return &w_; }
    const Widget *operator->() const noexcept { return &w_; }
    Widget &operator*() noexcept { return w_; }
    const Widget &operator*() const noexcept { return w_; }
    explicit operator bool() const noexcept { return static_cast<bool>(w_); }
    LazHandle raw() const noexcept { return w_.raw(); }

private:
    Widget w_;
};

// ============================================================================
// Helper Value Types: Strings, StringList, Clipboard, Canvas
// ============================================================================
class Strings {
public:
    explicit Strings(LazHandle h = nullptr) noexcept : h_(h) {}
    LazHandle raw() const noexcept { return h_; }
    explicit operator bool() const noexcept { return h_ != nullptr; }

    int32_t count() const { return LAZ_INVOKE(laz_strings_count, h_); }
    std::string at(int32_t i) const { return detail::copyStr(LAZ_INVOKE(laz_strings_get, h_, i)); }
    Strings &set(int32_t i, const std::string &v) { LAZ_INVOKE(laz_strings_set, h_, i, v.c_str()); return *this; }
    int32_t add(const std::string &v) { return LAZ_INVOKE(laz_strings_add, h_, v.c_str()); }
    Strings &insert(int32_t i, const std::string &v) { LAZ_INVOKE(laz_strings_insert, h_, i, v.c_str()); return *this; }
    Strings &removeAt(int32_t i) { LAZ_INVOKE(laz_strings_delete, h_, i); return *this; }
    Strings &clear() { LAZ_INVOKE(laz_strings_clear, h_); return *this; }
    int32_t indexOf(const std::string &v) const { return LAZ_INVOKE(laz_strings_index_of, h_, v.c_str()); }
    std::string text() const { return detail::copyStr(LAZ_INVOKE(laz_strings_get_text, h_)); }
    Strings &text(const std::string &v) { LAZ_INVOKE(laz_strings_set_text, h_, v.c_str()); return *this; }

    std::vector<std::string> toVector() const {
        int32_t n = count();
        std::vector<std::string> out;
        if (n > 0) {
            out.reserve(static_cast<size_t>(n));
            for (int32_t i = 0; i < n; ++i) out.push_back(at(i));
        }
        return out;
    }

protected:
    LazHandle h_;
};

class StringList : public Strings {
public:
    StringList() : Strings(LAZ_INVOKE(laz_create, "TStringList", nullptr)) {}
    ~StringList() { reset(); }
    StringList(const StringList &) = delete;
    StringList &operator=(const StringList &) = delete;
    StringList(StringList &&o) noexcept : Strings(o.h_) { o.h_ = nullptr; }
    StringList &operator=(StringList &&o) noexcept {
        if (this != &o) { reset(); h_ = o.h_; o.h_ = nullptr; }
        return *this;
    }
    void reset() noexcept {
        if (h_) {
            try { LAZ_INVOKE(laz_free, h_); } catch (...) {}
            h_ = nullptr;
        }
    }
};

class Clipboard {
public:
    static std::string text() { return detail::copyStr(LAZ_INVOKE0(laz_clipboard_get_text)); }
    static void setText(const std::string &v) { LAZ_INVOKE(laz_clipboard_set_text, v.c_str()); }
};

class Canvas {
public:
    explicit Canvas(LazHandle h = nullptr) noexcept : h_(h) {}
    LazHandle raw() const noexcept { return h_; }
    explicit operator bool() const noexcept { return h_ != nullptr; }

    Canvas &pen(uint32_t color, int32_t width = 1, int32_t style = 0) {
        LAZ_INVOKE(laz_canvas_set_pen, h_, color, width, style);
        return *this;
    }
    Canvas &brush(uint32_t color, int32_t style = 0) {
        LAZ_INVOKE(laz_canvas_set_brush, h_, color, style);
        return *this;
    }
    Canvas &font(const std::string &name, int32_t size, uint32_t color, bool bold = false) {
        LAZ_INVOKE(laz_canvas_set_font, h_, name.c_str(), size, color, bold ? 1 : 0);
        return *this;
    }
    Canvas &moveTo(int32_t x, int32_t y) { LAZ_INVOKE(laz_canvas_move_to, h_, x, y); return *this; }
    Canvas &lineTo(int32_t x, int32_t y) { LAZ_INVOKE(laz_canvas_line_to, h_, x, y); return *this; }
    Canvas &rectangle(int32_t x1, int32_t y1, int32_t x2, int32_t y2) {
        LAZ_INVOKE(laz_canvas_rectangle, h_, x1, y1, x2, y2);
        return *this;
    }
    Canvas &ellipse(int32_t x1, int32_t y1, int32_t x2, int32_t y2) {
        LAZ_INVOKE(laz_canvas_ellipse, h_, x1, y1, x2, y2);
        return *this;
    }
    Canvas &textOut(int32_t x, int32_t y, const std::string &text) {
        LAZ_INVOKE(laz_canvas_text_out, h_, x, y, text.c_str());
        return *this;
    }
    Canvas &polyline(const int32_t *xyPairs, int32_t pointCount) {
        if (xyPairs && pointCount >= 2) LAZ_INVOKE(laz_canvas_polyline, h_, xyPairs, pointCount, 0);
        return *this;
    }
    Canvas &polyline(const std::vector<int32_t> &xyPairs) {
        return polyline(xyPairs.data(), static_cast<int32_t>(xyPairs.size() / 2));
    }
    Canvas &polygon(const int32_t *xyPairs, int32_t pointCount) {
        if (xyPairs && pointCount >= 3) LAZ_INVOKE(laz_canvas_polyline, h_, xyPairs, pointCount, 1);
        return *this;
    }
    Canvas &polygon(const std::vector<int32_t> &xyPairs) {
        return polygon(xyPairs.data(), static_cast<int32_t>(xyPairs.size() / 2));
    }
    bool blitRgba(int32_t x, int32_t y, int32_t w, int32_t h, const uint8_t *rgba, int32_t strideBytes = 0) {
        return LAZ_INVOKE(laz_canvas_blit_rgba, h_, x, y, w, h, rgba, strideBytes) == LAZ_OK;
    }

private:
    LazHandle h_;
};

// Lightweight sub-object proxies (auto-returned by lazcpp_widgets.hpp for Font/BorderSpacing/ChildSizing)
class FontProxy {
public:
    explicit FontProxy(LazHandle h = nullptr) noexcept : h_(h) {}
    LazHandle raw() const noexcept { return h_; }
    explicit operator bool() const noexcept { return h_ != nullptr; }

    FontProxy &name(const std::string &v) { LAZ_INVOKE(laz_prop_set_str, h_, "Name", v.c_str()); return *this; }
    std::string name() const { return detail::copyStr(LAZ_INVOKE(laz_prop_get_str, h_, "Name")); }
    FontProxy &size(int32_t pt) { LAZ_INVOKE(laz_prop_set_int, h_, "Size", pt); return *this; }
    int32_t size() const { int64_t v = 0; LAZ_INVOKE(laz_prop_get_int, h_, "Size", &v); return static_cast<int32_t>(v); }
    FontProxy &color(uint32_t c) { LAZ_INVOKE(laz_prop_set_int, h_, "Color", c); return *this; }
    uint32_t color() const { int64_t v = 0; LAZ_INVOKE(laz_prop_get_int, h_, "Color", &v); return static_cast<uint32_t>(v); }
    FontProxy &style(const std::string &s) { LAZ_INVOKE(laz_prop_set_str, h_, "Style", s.c_str()); return *this; }
    std::string style() const { return detail::copyStr(LAZ_INVOKE(laz_prop_get_str, h_, "Style")); }
    FontProxy &bold(bool b) { detail::setFontBoldProp(h_, "Style", b); return *this; }

private:
    LazHandle h_;
};

class BorderSpacingProxy {
public:
    explicit BorderSpacingProxy(LazHandle h = nullptr) noexcept : h_(h) {}
    LazHandle raw() const noexcept { return h_; }
    explicit operator bool() const noexcept { return h_ != nullptr; }

    BorderSpacingProxy &around(int32_t px) { LAZ_INVOKE(laz_prop_set_int, h_, "Around", px); return *this; }
    int32_t around() const { int64_t v = 0; LAZ_INVOKE(laz_prop_get_int, h_, "Around", &v); return static_cast<int32_t>(v); }
    BorderSpacingProxy &left(int32_t px) { LAZ_INVOKE(laz_prop_set_int, h_, "Left", px); return *this; }
    BorderSpacingProxy &top(int32_t px) { LAZ_INVOKE(laz_prop_set_int, h_, "Top", px); return *this; }
    BorderSpacingProxy &right(int32_t px) { LAZ_INVOKE(laz_prop_set_int, h_, "Right", px); return *this; }
    BorderSpacingProxy &bottom(int32_t px) { LAZ_INVOKE(laz_prop_set_int, h_, "Bottom", px); return *this; }
    BorderSpacingProxy &innerBorder(int32_t px) { LAZ_INVOKE(laz_prop_set_int, h_, "InnerBorder", px); return *this; }

private:
    LazHandle h_;
};

class ChildSizingProxy {
public:
    explicit ChildSizingProxy(LazHandle h = nullptr) noexcept : h_(h) {}
    LazHandle raw() const noexcept { return h_; }
    explicit operator bool() const noexcept { return h_ != nullptr; }

    ChildSizingProxy &controlsPerLine(int32_t n) { LAZ_INVOKE(laz_prop_set_int, h_, "ControlsPerLine", n); return *this; }
    ChildSizingProxy &horizontalSpacing(int32_t px) { LAZ_INVOKE(laz_prop_set_int, h_, "HorizontalSpacing", px); return *this; }
    ChildSizingProxy &verticalSpacing(int32_t px) { LAZ_INVOKE(laz_prop_set_int, h_, "VerticalSpacing", px); return *this; }
    ChildSizingProxy &leftRightSpacing(int32_t px) { LAZ_INVOKE(laz_prop_set_int, h_, "LeftRightSpacing", px); return *this; }
    ChildSizingProxy &topBottomSpacing(int32_t px) { LAZ_INVOKE(laz_prop_set_int, h_, "TopBottomSpacing", px); return *this; }
    ChildSizingProxy &layout(const std::string &v) { LAZ_INVOKE(laz_prop_set_str, h_, "Layout", v.c_str()); return *this; }
    ChildSizingProxy &enlargeHorizontal(const std::string &v) { LAZ_INVOKE(laz_prop_set_str, h_, "EnlargeHorizontal", v.c_str()); return *this; }
    ChildSizingProxy &enlargeVertical(const std::string &v) { LAZ_INVOKE(laz_prop_set_str, h_, "EnlargeVertical", v.c_str()); return *this; }

private:
    LazHandle h_;
};

// ============================================================================
// Base CRTP Mixins: ComponentBase -> ControlBase -> WinControlBase
// All properties flow cleanly through the universal RTTI engine!
// ============================================================================
template <typename Derived>
class ComponentBase {
public:
    explicit ComponentBase(LazHandle h = nullptr) noexcept : h_(h) {}

    LazHandle raw() const noexcept { return h_; }
    bool valid() const noexcept { return h_ != nullptr; }
    explicit operator bool() const noexcept { return h_ != nullptr; }

    // Creates a thread-safe AliveToken that turns false automatically when this LCL component is destroyed.
    AliveToken aliveToken() const {
        if (!h_) return AliveToken();
        auto flag = std::make_shared<std::atomic<bool>>(true);
        std::unique_ptr<std::shared_ptr<std::atomic<bool>>> holder(new std::shared_ptr<std::atomic<bool>>(flag));
        struct Watcher {
            static void LAZ_CALL onDestroy(void *ud) {
                auto *sp = static_cast<std::shared_ptr<std::atomic<bool>> *>(ud);
                if (sp && *sp) (*sp)->store(false, std::memory_order_release);
                delete sp;
            }
        };
        if (LAZ_INVOKE(laz_watch_destroy, h_, &Watcher::onDestroy, holder.get()) != LAZ_OK) {
            return AliveToken();
        }
        holder.release();
        return AliveToken(std::move(flag));
    }

    std::string className() const { return detail::copyStr(LAZ_INVOKE(laz_class_name, h_)); }
    bool inheritsFrom(const char *cls) const { return LAZ_INVOKE(laz_inherits_from, h_, cls) != 0; }

    // Universal RTTI property access (supports dotted paths like "Font.Size", "BorderSpacing.Around")
    bool hasProp(const char *path) const { return LAZ_INVOKE(laz_prop_exists, h_, path) != 0; }

    Derived &setInt(const char *path, int64_t v) {
        int32_t rc = LAZ_INVOKE(laz_prop_set_int, h_, path, v);
        if (rc != LAZ_OK) detail::RuntimeState::get().reportError(rc, path ? path : "", detail::copyStr(LAZ_INVOKE0(laz_last_error_message)));
        return self();
    }
    int64_t getInt(const char *path) const {
        int64_t out = 0;
        int32_t rc = LAZ_INVOKE(laz_prop_get_int, h_, path, &out);
        if (rc != LAZ_OK) detail::RuntimeState::get().reportError(rc, path ? path : "", detail::copyStr(LAZ_INVOKE0(laz_last_error_message)));
        return out;
    }

    Derived &setBool(const char *path, bool v) { return setInt(path, v ? 1 : 0); }
    bool getBool(const char *path) const { return getInt(path) != 0; }

    Derived &setFloat(const char *path, double v) {
        int32_t rc = LAZ_INVOKE(laz_prop_set_float, h_, path, v);
        if (rc != LAZ_OK) detail::RuntimeState::get().reportError(rc, path ? path : "", detail::copyStr(LAZ_INVOKE0(laz_last_error_message)));
        return self();
    }
    double getFloat(const char *path) const {
        double out = 0.0;
        int32_t rc = LAZ_INVOKE(laz_prop_get_float, h_, path, &out);
        if (rc != LAZ_OK) detail::RuntimeState::get().reportError(rc, path ? path : "", detail::copyStr(LAZ_INVOKE0(laz_last_error_message)));
        return out;
    }

    Derived &setStr(const char *path, const std::string &v) {
        int32_t rc = LAZ_INVOKE(laz_prop_set_str, h_, path, v.c_str());
        if (rc != LAZ_OK) detail::RuntimeState::get().reportError(rc, path ? path : "", detail::copyStr(LAZ_INVOKE0(laz_last_error_message)));
        return self();
    }
    std::string getStr(const char *path) const {
        std::string res = detail::copyStr(LAZ_INVOKE(laz_prop_get_str, h_, path));
        int32_t rc = LAZ_INVOKE0(laz_last_error_code);
        if (rc != LAZ_OK) detail::RuntimeState::get().reportError(rc, path ? path : "", detail::copyStr(LAZ_INVOKE0(laz_last_error_message)));
        return res;
    }

    Derived &setObj(const char *path, LazHandle v) {
        int32_t rc = LAZ_INVOKE(laz_prop_set_obj, h_, path, v);
        if (rc != LAZ_OK) detail::RuntimeState::get().reportError(rc, path ? path : "", detail::copyStr(LAZ_INVOKE0(laz_last_error_message)));
        return self();
    }
    LazHandle getObj(const char *path) const {
        LazHandle res = LAZ_INVOKE(laz_prop_get_obj, h_, path);
        int32_t rc = LAZ_INVOKE0(laz_last_error_code);
        if (rc != LAZ_OK) detail::RuntimeState::get().reportError(rc, path ? path : "", detail::copyStr(LAZ_INVOKE0(laz_last_error_message)));
        return res;
    }

    // Declarative public method invocation (backed by spec/methods.json via laz_call_method)
    void callMethodVoid(const char *methodId, const LazVal *args = nullptr, int32_t argc = 0) const {
        int32_t rc = LAZ_INVOKE(laz_call_method, h_, methodId, args, argc, nullptr);
        if (rc != LAZ_OK) detail::RuntimeState::get().reportError(rc, methodId ? methodId : "", detail::copyStr(LAZ_INVOKE0(laz_last_error_message)));
    }
    int64_t callMethodInt(const char *methodId, const LazVal *args = nullptr, int32_t argc = 0) const {
        LazVal ret{};
        int32_t rc = LAZ_INVOKE(laz_call_method, h_, methodId, args, argc, &ret);
        if (rc == LAZ_OK && (ret.kind == LAZ_ARG_INT || ret.kind == LAZ_ARG_BOOL)) {
            return ret.v.i;
        }
        if (rc != LAZ_OK) detail::RuntimeState::get().reportError(rc, methodId ? methodId : "", detail::copyStr(LAZ_INVOKE0(laz_last_error_message)));
        return 0;
    }
    bool callMethodBool(const char *methodId, const LazVal *args = nullptr, int32_t argc = 0) const {
        return callMethodInt(methodId, args, argc) != 0;
    }
    double callMethodFloat(const char *methodId, const LazVal *args = nullptr, int32_t argc = 0) const {
        LazVal ret{};
        int32_t rc = LAZ_INVOKE(laz_call_method, h_, methodId, args, argc, &ret);
        if (rc == LAZ_OK) {
            if (ret.kind == LAZ_ARG_FLOAT) return ret.v.f;
            if (ret.kind == LAZ_ARG_INT || ret.kind == LAZ_ARG_BOOL) return static_cast<double>(ret.v.i);
        } else {
            detail::RuntimeState::get().reportError(rc, methodId ? methodId : "", detail::copyStr(LAZ_INVOKE0(laz_last_error_message)));
        }
        return 0.0;
    }
    std::string callMethodStr(const char *methodId, const LazVal *args = nullptr, int32_t argc = 0) const {
        LazVal ret{};
        int32_t rc = LAZ_INVOKE(laz_call_method, h_, methodId, args, argc, &ret);
        if (rc == LAZ_OK && ret.kind == LAZ_ARG_STR) {
            return detail::copyStr(ret.v.s);
        }
        if (rc != LAZ_OK) detail::RuntimeState::get().reportError(rc, methodId ? methodId : "", detail::copyStr(LAZ_INVOKE0(laz_last_error_message)));
        return std::string();
    }
    LazHandle callMethodObj(const char *methodId, const LazVal *args = nullptr, int32_t argc = 0) const {
        LazVal ret{};
        int32_t rc = LAZ_INVOKE(laz_call_method, h_, methodId, args, argc, &ret);
        if (rc == LAZ_OK && ret.kind == LAZ_ARG_OBJ) {
            return ret.v.obj;
        }
        if (rc != LAZ_OK) detail::RuntimeState::get().reportError(rc, methodId ? methodId : "", detail::copyStr(LAZ_INVOKE0(laz_last_error_message)));
        return nullptr;
    }

    Derived &name(const std::string &v) { return setStr("Name", v); }
    std::string name() const { return getStr("Name"); }
    Derived &tag(int64_t v) { return setInt("Tag", v); }
    int64_t tag() const { return getInt("Tag"); }

    template <typename TargetWidget>
    TargetWidget find(const std::string &componentName) const {
#ifdef LAZCPP_USE_STATIC
        ::laz::detail::ensureRegistered<TargetWidget>();
#endif
        return TargetWidget(LAZ_INVOKE(laz_find_component, h_, componentName.c_str()));
    }

    Derived &onEvent(const char *eventName, std::function<void()> fn) {
        detail::bindNotifyVoid(h_, eventName, std::move(fn));
        return self();
    }
    Derived &onEvent(const char *eventName, std::function<void(LazHandle)> fn) {
        detail::bindNotifySender(h_, eventName, std::move(fn));
        return self();
    }
    Derived &clearEvent(const char *eventName) {
        LAZ_INVOKE(laz_on_notify, h_, eventName, nullptr, nullptr, nullptr);
        return self();
    }

protected:
    Derived &self() noexcept { return static_cast<Derived &>(*this); }
    LazHandle h_;
};

template <typename Derived>
class ControlBase : public ComponentBase<Derived> {
protected:
    using Base = ComponentBase<Derived>;
    using Base::h_;
    using Base::self;

public:
    using Base::Base;

    Derived &parent(LazHandle p) { LAZ_INVOKE(laz_set_parent, h_, p); return self(); }
    template <typename ParentWidget>
    Derived &parent(const ParentWidget &p) { return parent(p.raw()); }
    LazHandle parent() const { return LAZ_INVOKE(laz_get_parent, h_); }

    Derived &left(int32_t v) { return this->setInt("Left", v); }
    int32_t left() const { return static_cast<int32_t>(this->getInt("Left")); }
    Derived &top(int32_t v) { return this->setInt("Top", v); }
    int32_t top() const { return static_cast<int32_t>(this->getInt("Top")); }
    Derived &width(int32_t v) { return this->setInt("Width", v); }
    int32_t width() const { return static_cast<int32_t>(this->getInt("Width")); }
    Derived &height(int32_t v) { return this->setInt("Height", v); }
    int32_t height() const { return static_cast<int32_t>(this->getInt("Height")); }

    Derived &bounds(int32_t x, int32_t y, int32_t w, int32_t h) {
        LAZ_INVOKE(laz_set_bounds, h_, x, y, w, h);
        return self();
    }
    Derived &align(LazAlign a) { return this->setInt("Align", static_cast<int64_t>(a)); }
    Derived &align(const std::string &enumName) { return this->setStr("Align", enumName); }
    Derived &anchors(const std::string &setExpr) { return this->setStr("Anchors", setExpr); }

    Derived &margin(int32_t around) { return this->setInt("BorderSpacing.Around", around); }
    Derived &margin(int32_t l, int32_t t, int32_t r, int32_t b) {
        this->setInt("BorderSpacing.Left", l);
        this->setInt("BorderSpacing.Top", t);
        this->setInt("BorderSpacing.Right", r);
        this->setInt("BorderSpacing.Bottom", b);
        return self();
    }

    Derived &caption(const std::string &v) { return this->setStr("Caption", v); }
    std::string caption() const { return this->getStr("Caption"); }
    Derived &enabled(bool v) { return this->setBool("Enabled", v); }
    bool enabled() const { return this->getBool("Enabled"); }
    Derived &visible(bool v) { return this->setBool("Visible", v); }
    bool visible() const { return this->getBool("Visible"); }
    Derived &hint(const std::string &v) { return this->setStr("Hint", v); }
    Derived &showHint(bool v) { return this->setBool("ShowHint", v); }
    Derived &color(uint32_t c) { return this->setInt("Color", c); }
    Derived &fontSize(int32_t pt) { return this->setInt("Font.Size", pt); }
    Derived &fontColor(uint32_t c) { return this->setInt("Font.Color", c); }
    Derived &fontBold(bool b) { detail::setFontBoldProp(h_, "Font.Style", b); return self(); }
    FontProxy font() const { return FontProxy(this->getObj("Font")); }
    BorderSpacingProxy borderSpacing() const { return BorderSpacingProxy(this->getObj("BorderSpacing")); }

    Derived &show() { LAZ_INVOKE(laz_show, h_); return self(); }
    Derived &hide() { LAZ_INVOKE(laz_hide, h_); return self(); }
    Derived &invalidate() { LAZ_INVOKE(laz_invalidate, h_); return self(); }
    Derived &repaint() { LAZ_INVOKE(laz_repaint, h_); return self(); }
    Derived &bringToFront() { LAZ_INVOKE(laz_bring_to_front, h_); return self(); }
    Derived &sendToBack() { LAZ_INVOKE(laz_send_to_back, h_); return self(); }

    Derived &onClick(std::function<void()> fn) { return this->onEvent("OnClick", std::move(fn)); }
    Derived &onClick(std::function<void(LazHandle)> fn) { return this->onEvent("OnClick", std::move(fn)); }
    Derived &onClick(std::nullptr_t) { return this->clearEvent("OnClick"); }
    Derived &onDblClick(std::function<void()> fn) { return this->onEvent("OnDblClick", std::move(fn)); }

    Derived &onMouseEvent(const char *evName, std::function<void(int32_t, uint32_t, int32_t, int32_t)> fn) {
        if (!fn) { LAZ_INVOKE(laz_on_mouse, h_, evName, nullptr, nullptr, nullptr); return self(); }
        using Box = detail::CallbackBox<std::function<void(int32_t, uint32_t, int32_t, int32_t)>>;
        struct Thunk {
            static void LAZ_CALL invoke(LazHandle, int32_t btn, uint32_t shift, int32_t x, int32_t y, void *ud) {
                auto *b = static_cast<Box *>(ud);
                typename Box::Guard guard(b);
                try { b->fn(btn, shift, x, y); }
                catch (const std::exception &ex) { detail::RuntimeState::get().reportException(ex); }
                catch (...) { detail::RuntimeState::get().reportException(std::runtime_error("unknown C++ exception in mouse callback")); }
            }
        };
        std::unique_ptr<Box> box(new Box(std::move(fn)));
        LAZ_INVOKE(laz_on_mouse, h_, evName, &Thunk::invoke, box.get(), &Box::destroy);
        box.release();
        return self();
    }
    Derived &onMouseDown(std::function<void(int32_t, uint32_t, int32_t, int32_t)> fn) { return onMouseEvent("OnMouseDown", std::move(fn)); }
    Derived &onMouseUp(std::function<void(int32_t, uint32_t, int32_t, int32_t)> fn) { return onMouseEvent("OnMouseUp", std::move(fn)); }
    Derived &onMouseMove(std::function<void(uint32_t, int32_t, int32_t)> fn) {
        if (!fn) return onMouseEvent("OnMouseMove", nullptr);
        return onMouseEvent("OnMouseMove", [fn](int32_t, uint32_t shift, int32_t x, int32_t y) {
            fn(shift, x, y);
        });
    }
    Derived &onMouseMove(std::function<void(int32_t, uint32_t, int32_t, int32_t)> fn) { return onMouseEvent("OnMouseMove", std::move(fn)); }
    Derived &onMouseMove(std::nullptr_t) { return onMouseEvent("OnMouseMove", nullptr); }
    Derived &onMouseWheel(std::function<void(int32_t, uint32_t, int32_t, int32_t, bool &)> fn) {
        if (!fn) { LAZ_INVOKE(laz_on_mouse_wheel, h_, nullptr, nullptr, nullptr); return self(); }
        using Box = detail::CallbackBox<std::function<void(int32_t, uint32_t, int32_t, int32_t, bool &)>>;
        struct Thunk {
            static void LAZ_CALL invoke(LazHandle, int32_t delta, uint32_t shift, int32_t x, int32_t y, int32_t *handled, void *ud) {
                auto *b = static_cast<Box *>(ud);
                typename Box::Guard guard(b);
                bool hFlag = (handled && *handled != 0);
                try { b->fn(delta, shift, x, y, hFlag); }
                catch (const std::exception &ex) { detail::RuntimeState::get().reportException(ex); }
                catch (...) { detail::RuntimeState::get().reportException(std::runtime_error("unknown C++ exception in mouse wheel callback")); }
                if (handled) *handled = hFlag ? 1 : 0;
            }
        };
        std::unique_ptr<Box> box(new Box(std::move(fn)));
        LAZ_INVOKE(laz_on_mouse_wheel, h_, &Thunk::invoke, box.get(), &Box::destroy);
        box.release();
        return self();
    }
};

template <typename Derived>
class WinControlBase : public ControlBase<Derived> {
protected:
    using Base = ControlBase<Derived>;
    using Base::h_;
    using Base::self;

public:
    using Base::Base;

#ifdef _WIN32
    HWND hwnd() const { return reinterpret_cast<HWND>(LAZ_INVOKE(laz_get_hwnd, h_)); }
#else
    uintptr_t hwnd() const { return LAZ_INVOKE(laz_get_hwnd, h_); }
#endif

    Derived &focus() { LAZ_INVOKE(laz_focus, h_); return self(); }
    bool focused() const { return LAZ_INVOKE(laz_focused, h_) != 0; }
    Derived &doubleBuffered(bool v) { return this->setBool("DoubleBuffered", v); }
    int32_t controlCount() const { return LAZ_INVOKE(laz_control_count, h_); }

    Derived &padding(int32_t lr, int32_t tb) {
        this->setInt("ChildSizing.LeftRightSpacing", lr);
        this->setInt("ChildSizing.TopBottomSpacing", tb);
        return self();
    }
    Derived &padding(int32_t all) { return padding(all, all); }

    Derived &gridLayout(int32_t cols, int32_t hGap = 8, int32_t vGap = 8) {
        this->setInt("ChildSizing.ControlsPerLine", cols);
        this->setInt("ChildSizing.HorizontalSpacing", hGap);
        this->setInt("ChildSizing.VerticalSpacing", vGap);
        this->setStr("ChildSizing.Layout", "cclLeftToRightThenTopToBottom");
        this->setStr("ChildSizing.EnlargeHorizontal", "crsHomogenousChildResize");
        return self();
    }
    ChildSizingProxy childSizing() const { return ChildSizingProxy(this->getObj("ChildSizing")); }

    Derived &onKeyEvent(const char *evName, std::function<void(uint16_t &, uint32_t)> fn) {
        if (!fn) { LAZ_INVOKE(laz_on_key, h_, evName, nullptr, nullptr, nullptr); return self(); }
        using Box = detail::CallbackBox<std::function<void(uint16_t &, uint32_t)>>;
        struct Thunk {
            static void LAZ_CALL invoke(LazHandle, uint16_t *key, uint32_t shift, void *ud) {
                auto *b = static_cast<Box *>(ud);
                typename Box::Guard guard(b);
                uint16_t localKey = key ? *key : 0;
                try { b->fn(localKey, shift); }
                catch (const std::exception &ex) { detail::RuntimeState::get().reportException(ex); }
                catch (...) { detail::RuntimeState::get().reportException(std::runtime_error("unknown C++ exception in key callback")); }
                if (key) *key = localKey;
            }
        };
        std::unique_ptr<Box> box(new Box(std::move(fn)));
        LAZ_INVOKE(laz_on_key, h_, evName, &Thunk::invoke, box.get(), &Box::destroy);
        box.release();
        return self();
    }
    Derived &onKeyDown(std::function<void(uint16_t &, uint32_t)> fn) { return onKeyEvent("OnKeyDown", std::move(fn)); }
    Derived &onKeyUp(std::function<void(uint16_t &, uint32_t)> fn) { return onKeyEvent("OnKeyUp", std::move(fn)); }

    template <typename ChildWidget, typename... Args>
    ChildWidget add(Args &&...args) {
#ifdef LAZCPP_USE_STATIC
        ::laz::detail::ensureRegistered<ChildWidget>();
#endif
        return ChildWidget::create(h_, h_, std::forward<Args>(args)...);
    }
};

// Generic handle wrapper for arbitrary LCL classes without a specialized subclass
class Widget : public WinControlBase<Widget> {
public:
    using WinControlBase::WinControlBase;
    static Widget createByClass(const char *className, LazHandle owner, LazHandle parent = nullptr) {
        return Widget(LAZ_INVOKE(laz_create_control, className, owner, parent));
    }
};

#ifdef _WIN32
namespace detail {
namespace win32dark {

constexpr COLORREF kBgWindow  = RGB(30, 32, 38);   // #1E2026 titlebar, menubar, toolbar, statusbar, form
constexpr COLORREF kBgSurface = RGB(38, 41, 49);   // #262931 active tab, groupbox, headers
constexpr COLORREF kBgEditor  = RGB(24, 26, 32);   // #181A20 tree, memo, edit, grid, listview
constexpr COLORREF kBgHover   = RGB(52, 56, 68);   // #343844 hover pill
constexpr COLORREF kBgPressed = RGB(64, 70, 84);   // #404654 pressed pill
constexpr COLORREF kAccent    = RGB(76, 154, 255); // #4C9AFF active tab top accent
constexpr COLORREF kBorder    = RGB(58, 63, 76);   // #3A3F4C subtle 1px border
constexpr COLORREF kText      = RGB(228, 231, 238);// #E4E7EE primary text
constexpr COLORREF kTextMuted = RGB(158, 165, 180);// #9EA5B4 inactive tab / status text

constexpr UINT kWmUahDrawMenu     = 0x0091u;
constexpr UINT kWmUahDrawMenuItem = 0x0092u;

constexpr UINT kTcmGetItemCount = 0x1304u;
constexpr UINT kTcmGetItemRect  = 0x130Au;
constexpr UINT kTcmGetCurSel    = 0x130Bu;
constexpr UINT kTcmAdjustRect   = 0x1328u;
constexpr UINT kTcmGetItemW     = 0x133Cu;
constexpr UINT kTcifText        = 0x0001u;

constexpr UINT kSbGetParts      = 0x0406u;
constexpr UINT kSbGetRect       = 0x040Au;
constexpr UINT kSbGetTextLenW   = 0x040Cu;
constexpr UINT kSbGetTextW      = 0x040Du;
constexpr UINT kSbIsSimple      = 0x040Eu;

constexpr UINT kLvmSetBkColor     = 0x1001u;
constexpr UINT kLvmSetTextColor   = 0x1024u;
constexpr UINT kLvmSetTextBkColor = 0x1026u;
constexpr UINT kLvmGetHeader      = 0x101Fu;

constexpr UINT kHdmGetItemCount = 0x1200u;
constexpr UINT kHdmGetItemRect  = 0x1207u;
constexpr UINT kHdmGetItemW     = 0x120Bu;
constexpr UINT kHdiText         = 0x0002u;
constexpr UINT kHdiFormat       = 0x0004u;

constexpr UINT kPbmGetRange     = 0x0407u;
constexpr UINT kPbmGetPos       = 0x0408u;

constexpr UINT_PTR kSubForm        = 0x4C415A01u;
constexpr UINT_PTR kSubToolBar     = 0x4C415A02u;
constexpr UINT_PTR kSubPageControl = 0x4C415A03u;
constexpr UINT_PTR kSubStatusBar   = 0x4C415A04u;
constexpr UINT_PTR kSubDarkBorder  = 0x4C415A05u;
constexpr UINT_PTR kSubSplitter    = 0x4C415A06u;
constexpr UINT_PTR kSubHeader      = 0x4C415A07u;
constexpr UINT_PTR kSubTabSheet    = 0x4C415A08u;
constexpr UINT_PTR kSubProgressBar = 0x4C415A09u;

using SubclassProcFn   = LRESULT (CALLBACK *)(HWND, UINT, WPARAM, LPARAM, UINT_PTR, DWORD_PTR);
using SetSubclassFn    = BOOL (WINAPI *)(HWND, SubclassProcFn, UINT_PTR, DWORD_PTR);
using RemoveSubclassFn = BOOL (WINAPI *)(HWND, SubclassProcFn, UINT_PTR);
using DefSubclassFn    = LRESULT (WINAPI *)(HWND, UINT, WPARAM, LPARAM);

struct ComCtlApi {
    SetSubclassFn set = nullptr;
    RemoveSubclassFn remove = nullptr;
    DefSubclassFn defProc = nullptr;
    ComCtlApi() noexcept {
        HMODULE mod = GetModuleHandleA("comctl32.dll");
        if (!mod) mod = LoadLibraryA("comctl32.dll");
        if (mod) {
            set = reinterpret_cast<SetSubclassFn>(reinterpret_cast<void *>(GetProcAddress(mod, "SetWindowSubclass")));
            remove = reinterpret_cast<RemoveSubclassFn>(reinterpret_cast<void *>(GetProcAddress(mod, "RemoveWindowSubclass")));
            defProc = reinterpret_cast<DefSubclassFn>(reinterpret_cast<void *>(GetProcAddress(mod, "DefSubclassProc")));
        }
    }
    static const ComCtlApi &get() noexcept {
        static ComCtlApi api;
        return api;
    }
};

struct UxThemeApi {
    using SetWindowThemeFn      = HRESULT (WINAPI *)(HWND, LPCWSTR, LPCWSTR);
    using AllowDarkForWndFn     = BOOL (WINAPI *)(HWND, BOOL);
    using SetPreferredAppModeFn = int (WINAPI *)(int);
    using FlushMenuThemesFn     = void (WINAPI *)(void);

    SetWindowThemeFn setWindowTheme = nullptr;
    AllowDarkForWndFn allowDarkForWindow = nullptr;
    SetPreferredAppModeFn setPreferredAppMode = nullptr;
    FlushMenuThemesFn flushMenuThemes = nullptr;

    UxThemeApi() noexcept {
        HMODULE mod = GetModuleHandleA("uxtheme.dll");
        if (!mod) mod = LoadLibraryA("uxtheme.dll");
        if (mod) {
            setWindowTheme = reinterpret_cast<SetWindowThemeFn>(
                reinterpret_cast<void *>(GetProcAddress(mod, "SetWindowTheme")));
            allowDarkForWindow = reinterpret_cast<AllowDarkForWndFn>(
                reinterpret_cast<void *>(GetProcAddress(mod, MAKEINTRESOURCEA(133))));
            setPreferredAppMode = reinterpret_cast<SetPreferredAppModeFn>(
                reinterpret_cast<void *>(GetProcAddress(mod, MAKEINTRESOURCEA(135))));
            flushMenuThemes = reinterpret_cast<FlushMenuThemesFn>(
                reinterpret_cast<void *>(GetProcAddress(mod, MAKEINTRESOURCEA(136))));
        }
    }
    static const UxThemeApi &get() noexcept {
        static UxThemeApi api;
        return api;
    }
};

struct UahMenu {
    HMENU hmenu;
    HDC hdc;
    DWORD dwFlags;
};

struct UahMenuItemMetrics {
    union {
        struct { DWORD cx; DWORD cy; } rgsizeBar[2];
        struct { DWORD cx; DWORD cy; } rgsizePopup[4];
    };
};

struct UahMenuPopupMetrics {
    DWORD rgcx[4];
    DWORD fUpdateMaxWidths;
};

struct UahMenuItem {
    int iPosition;
    UahMenuItemMetrics umim;
    UahMenuPopupMetrics umpm;
};

struct UahDrawMenuItem {
    DRAWITEMSTRUCT dis;
    UahMenu um;
    UahMenuItem umi;
};

struct TcItemW {
    UINT mask;
    DWORD dwState;
    DWORD dwStateMask;
    LPWSTR pszText;
    int cchTextMax;
    int iImage;
    LPARAM lParam;
};

struct HdItemW {
    UINT mask;
    int cxy;
    LPWSTR pszText;
    HBITMAP hbm;
    int cchTextMax;
    int fmt;
    LPARAM lParam;
    int iImage;
    int iOrder;
    UINT type;
    void *pvFilter;
    UINT state;
};

inline std::wstring utf8ToWide(const std::string &s) {
    if (s.empty()) return std::wstring();
    int n = MultiByteToWideChar(CP_UTF8, 0, s.data(), static_cast<int>(s.size()), nullptr, 0);
    if (n <= 0) return std::wstring();
    std::wstring w(static_cast<size_t>(n), L'\0');
    MultiByteToWideChar(CP_UTF8, 0, s.data(), static_cast<int>(s.size()), &w[0], n);
    return w;
}

inline HFONT createUiFont(bool bold = false) noexcept {
    NONCLIENTMETRICSW ncm{};
    ncm.cbSize = sizeof(NONCLIENTMETRICSW);
    if (SystemParametersInfoW(SPI_GETNONCLIENTMETRICS, sizeof(ncm), &ncm, 0)) {
        LOGFONTW lf = ncm.lfMessageFont;
        if (bold) lf.lfWeight = FW_SEMIBOLD;
        lf.lfQuality = CLEARTYPE_QUALITY;
        return CreateFontIndirectW(&lf);
    }
    return nullptr;
}

inline void fillSolid(HDC hdc, const RECT &rc, COLORREF col) noexcept {
    HBRUSH br = CreateSolidBrush(col);
    FillRect(hdc, &rc, br);
    DeleteObject(br);
}

inline void drawDarkMenuBarNc(HWND hwnd) noexcept {
    HMENU hMenu = GetMenu(hwnd);
    if (!hMenu) return;
    MENUBARINFO mbi{};
    mbi.cbSize = sizeof(MENUBARINFO);
    if (!GetMenuBarInfo(hwnd, static_cast<LONG>(0xFFFFFFFDu) /* OBJID_MENU */, 0, &mbi)) return;
    RECT rcWin{};
    GetWindowRect(hwnd, &rcWin);
    RECT rcBar = mbi.rcBar;
    OffsetRect(&rcBar, -rcWin.left, -rcWin.top);
    HDC hdc = GetWindowDC(hwnd);
    if (!hdc) return;

    RECT rcFull = rcBar;
    rcFull.bottom += 1;
    fillSolid(hdc, rcFull, kBgWindow);

    HFONT font = createUiFont(false);
    HGDIOBJ oldFont = font ? SelectObject(hdc, font) : nullptr;
    SetBkMode(hdc, TRANSPARENT);
    SetTextColor(hdc, kText);

    int itemCount = GetMenuItemCount(hMenu);
    for (int i = 0; i < itemCount; ++i) {
        MENUBARINFO itemMbi{};
        itemMbi.cbSize = sizeof(MENUBARINFO);
        if (!GetMenuBarInfo(hwnd, static_cast<LONG>(0xFFFFFFFDu), static_cast<LONG>(i + 1), &itemMbi)) continue;
        RECT rcItem = itemMbi.rcBar;
        OffsetRect(&rcItem, -rcWin.left, -rcWin.top);
        wchar_t buf[256] = {};
        MENUITEMINFOW mii{};
        mii.cbSize = sizeof(MENUITEMINFOW);
        mii.fMask = MIIM_STRING | MIIM_STATE;
        mii.dwTypeData = buf;
        mii.cch = 255;
        if (!GetMenuItemInfoW(hMenu, static_cast<UINT>(i), TRUE, &mii)) continue;
        bool disabled = (mii.fState & (MFS_DISABLED | MFS_GRAYED)) != 0;
        SetTextColor(hdc, disabled ? kTextMuted : kText);
        DrawTextW(hdc, buf, -1, &rcItem, DT_CENTER | DT_VCENTER | DT_SINGLELINE | DT_HIDEPREFIX);
    }

    RECT rcLine{rcBar.left, rcBar.bottom, rcBar.right, rcBar.bottom + 1};
    fillSolid(hdc, rcLine, kBorder);

    if (oldFont) SelectObject(hdc, oldFont);
    if (font) DeleteObject(font);
    ReleaseDC(hwnd, hdc);
}

inline LRESULT CALLBACK formProc(HWND hwnd, UINT msg, WPARAM wp, LPARAM lp,
                                 UINT_PTR id, DWORD_PTR ref) {
    (void)ref;
    const auto &cc = ComCtlApi::get();
    switch (msg) {
    case kWmUahDrawMenu: {
        auto *pUDM = reinterpret_cast<UahMenu *>(lp);
        if (pUDM && pUDM->hdc) {
            MENUBARINFO mbi{};
            mbi.cbSize = sizeof(MENUBARINFO);
            if (GetMenuBarInfo(hwnd, static_cast<LONG>(0xFFFFFFFDu), 0, &mbi)) {
                RECT rcWin{};
                GetWindowRect(hwnd, &rcWin);
                RECT rcBar = mbi.rcBar;
                OffsetRect(&rcBar, -rcWin.left, -rcWin.top);
                rcBar.bottom += 1;
                fillSolid(pUDM->hdc, rcBar, kBgWindow);
            }
            return 0;
        }
        break;
    }
    case kWmUahDrawMenuItem: {
        auto *pUDMI = reinterpret_cast<UahDrawMenuItem *>(lp);
        if (pUDMI && pUDMI->um.hdc) {
            wchar_t buf[256] = {};
            MENUITEMINFOW mii{};
            mii.cbSize = sizeof(MENUITEMINFOW);
            mii.fMask = MIIM_STRING;
            mii.dwTypeData = buf;
            mii.cch = 255;
            GetMenuItemInfoW(pUDMI->um.hmenu, static_cast<UINT>(pUDMI->umi.iPosition), TRUE, &mii);

            bool hot = (pUDMI->dis.itemState & (ODS_HOTLIGHT | ODS_SELECTED)) != 0;
            bool disabled = (pUDMI->dis.itemState & (ODS_DISABLED | ODS_INACTIVE | ODS_GRAYED)) != 0;
            fillSolid(pUDMI->um.hdc, pUDMI->dis.rcItem, hot ? kBgHover : kBgWindow);

            HFONT font = createUiFont(false);
            HGDIOBJ oldFont = font ? SelectObject(pUDMI->um.hdc, font) : nullptr;
            SetBkMode(pUDMI->um.hdc, TRANSPARENT);
            SetTextColor(pUDMI->um.hdc, disabled ? kTextMuted : kText);
            DWORD dtFlags = DT_CENTER | DT_VCENTER | DT_SINGLELINE;
            if (pUDMI->dis.itemState & ODS_NOACCEL) dtFlags |= DT_HIDEPREFIX;
            DrawTextW(pUDMI->um.hdc, buf, -1, &pUDMI->dis.rcItem, dtFlags);
            if (oldFont) SelectObject(pUDMI->um.hdc, oldFont);
            if (font) DeleteObject(font);
            return 0;
        }
        break;
    }
    case WM_NCPAINT:
    case WM_NCACTIVATE: {
        LRESULT r = cc.defProc(hwnd, msg, wp, lp);
        drawDarkMenuBarNc(hwnd);
        return r;
    }
    case WM_NCDESTROY:
        if (cc.remove) cc.remove(hwnd, &formProc, id);
        break;
    default:
        break;
    }
    return cc.defProc(hwnd, msg, wp, lp);
}

inline LRESULT CALLBACK toolBarProc(HWND hwnd, UINT msg, WPARAM wp, LPARAM lp,
                                    UINT_PTR id, DWORD_PTR ref) {
    const auto &cc = ComCtlApi::get();
    LazHandle tb = reinterpret_cast<LazHandle>(ref);
    switch (msg) {
    case WM_ERASEBKGND:
        return 1;
    case WM_MOUSEMOVE: {
        TRACKMOUSEEVENT tme{};
        tme.cbSize = sizeof(tme);
        tme.dwFlags = TME_LEAVE;
        tme.hwndTrack = hwnd;
        TrackMouseEvent(&tme);
        InvalidateRect(hwnd, nullptr, FALSE);
        break;
    }
    case WM_MOUSELEAVE:
    case WM_LBUTTONDOWN:
    case WM_LBUTTONUP:
        InvalidateRect(hwnd, nullptr, FALSE);
        break;
    case WM_PAINT: {
        PAINTSTRUCT ps{};
        HDC hdc = BeginPaint(hwnd, &ps);
        RECT rc{};
        GetClientRect(hwnd, &rc);
        int w = rc.right - rc.left;
        int h = rc.bottom - rc.top;
        if (hdc && w > 0 && h > 0) {
            HDC memDc = CreateCompatibleDC(hdc);
            HBITMAP bmp = CreateCompatibleBitmap(hdc, w, h);
            HGDIOBJ oldBmp = SelectObject(memDc, bmp);

            fillSolid(memDc, rc, kBgWindow);
            RECT divRc{0, h - 1, w, h};
            fillSolid(memDc, divRc, kBorder);

            POINT pt{-10000, -10000};
            GetCursorPos(&pt);
            ScreenToClient(hwnd, &pt);
            bool lDown = (GetKeyState(VK_LBUTTON) & 0x8000) != 0;

            HFONT font = createUiFont(false);
            HGDIOBJ oldFont = font ? SelectObject(memDc, font) : nullptr;
            SetBkMode(memDc, TRANSPARENT);

            if (tb) {
                int32_t cnt = LAZ_INVOKE(laz_control_count, tb);
                for (int32_t i = 0; i < cnt; ++i) {
                    LazHandle btn = LAZ_INVOKE(laz_control_at, tb, i);
                    if (!btn) continue;
                    int64_t vis = 1;
                    if (LAZ_INVOKE(laz_prop_get_int, btn, "Visible", &vis) == LAZ_OK && vis == 0) continue;
                    int32_t bx = 0, by = 0, bw = 0, bh = 0;
                    LAZ_INVOKE(laz_get_bounds, btn, &bx, &by, &bw, &bh);
                    if (bw <= 0 || bh <= 0) continue;
                    std::string cap = copyStr(LAZ_INVOKE(laz_prop_get_str, btn, "Caption"));
                    int64_t styleVal = 0;
                    LAZ_INVOKE(laz_prop_get_int, btn, "Style", &styleVal);
                    if (styleVal == LAZ_TBS_SEPARATOR || styleVal == LAZ_TBS_DIVIDER || (cap.empty() && bw <= 12)) {
                        int sx = bx + bw / 2;
                        RECT sepRc{sx, by + 5, sx + 1, by + bh - 5};
                        fillSolid(memDc, sepRc, kBorder);
                        continue;
                    }
                    int64_t en = 1;
                    LAZ_INVOKE(laz_prop_get_int, btn, "Enabled", &en);
                    RECT brc{bx + 2, by + 2, bx + bw - 2, by + bh - 2};
                    bool hover = (en != 0) && PtInRect(&brc, pt);
                    if (hover) {
                        HBRUSH pillBr = CreateSolidBrush(lDown ? kBgPressed : kBgHover);
                        HPEN pillPen = CreatePen(PS_SOLID, 1, kBorder);
                        HGDIOBJ oldBr = SelectObject(memDc, pillBr);
                        HGDIOBJ oldPen = SelectObject(memDc, pillPen);
                        RoundRect(memDc, brc.left, brc.top, brc.right, brc.bottom, 6, 6);
                        SelectObject(memDc, oldPen);
                        SelectObject(memDc, oldBr);
                        DeleteObject(pillPen);
                        DeleteObject(pillBr);
                    }
                    std::wstring wcap = utf8ToWide(cap);
                    SetTextColor(memDc, en ? kText : kTextMuted);
                    DrawTextW(memDc, wcap.c_str(), -1, &brc, DT_CENTER | DT_VCENTER | DT_SINGLELINE | DT_END_ELLIPSIS);
                }
            }

            if (oldFont) SelectObject(memDc, oldFont);
            if (font) DeleteObject(font);
            BitBlt(hdc, 0, 0, w, h, memDc, 0, 0, SRCCOPY);
            SelectObject(memDc, oldBmp);
            DeleteObject(bmp);
            DeleteDC(memDc);
        }
        EndPaint(hwnd, &ps);
        return 0;
    }
    case WM_NCDESTROY:
        if (cc.remove) cc.remove(hwnd, &toolBarProc, id);
        break;
    default:
        break;
    }
    return cc.defProc(hwnd, msg, wp, lp);
}

inline LRESULT CALLBACK pageControlProc(HWND hwnd, UINT msg, WPARAM wp, LPARAM lp,
                                        UINT_PTR id, DWORD_PTR ref) {
    (void)ref;
    const auto &cc = ComCtlApi::get();
    switch (msg) {
    case WM_ERASEBKGND:
        return 1;
    case WM_MOUSEMOVE: {
        TRACKMOUSEEVENT tme{};
        tme.cbSize = sizeof(tme);
        tme.dwFlags = TME_LEAVE;
        tme.hwndTrack = hwnd;
        TrackMouseEvent(&tme);
        InvalidateRect(hwnd, nullptr, FALSE);
        break;
    }
    case WM_MOUSELEAVE:
        InvalidateRect(hwnd, nullptr, FALSE);
        break;
    case WM_PAINT: {
        PAINTSTRUCT ps{};
        HDC hdc = BeginPaint(hwnd, &ps);
        RECT rc{};
        GetClientRect(hwnd, &rc);
        int w = rc.right - rc.left;
        int h = rc.bottom - rc.top;
        if (hdc && w > 0 && h > 0) {
            HDC memDc = CreateCompatibleDC(hdc);
            HBITMAP bmp = CreateCompatibleBitmap(hdc, w, h);
            HGDIOBJ oldBmp = SelectObject(memDc, bmp);

            fillSolid(memDc, rc, kBgWindow);

            RECT paneRc = rc;
            SendMessageW(hwnd, kTcmAdjustRect, FALSE, reinterpret_cast<LPARAM>(&paneRc));
            RECT borderRc{rc.left, paneRc.top - 2, rc.right, rc.bottom};
            if (borderRc.top < 0) borderRc.top = 0;

            fillSolid(memDc, borderRc, kBgSurface);
            HPEN bPen = CreatePen(PS_SOLID, 1, kBorder);
            HGDIOBJ oldPen = SelectObject(memDc, bPen);
            HGDIOBJ oldBr = SelectObject(memDc, GetStockObject(NULL_BRUSH));
            Rectangle(memDc, borderRc.left, borderRc.top, borderRc.right, borderRc.bottom);
            SelectObject(memDc, oldBr);
            SelectObject(memDc, oldPen);
            DeleteObject(bPen);

            POINT pt{-10000, -10000};
            GetCursorPos(&pt);
            ScreenToClient(hwnd, &pt);

            int count = static_cast<int>(SendMessageW(hwnd, kTcmGetItemCount, 0, 0));
            int curSel = static_cast<int>(SendMessageW(hwnd, kTcmGetCurSel, 0, 0));
            HFONT normFont = createUiFont(false);
            HFONT boldFont = createUiFont(true);
            SetBkMode(memDc, TRANSPARENT);

            for (int i = 0; i < count; ++i) {
                RECT trc{};
                if (!SendMessageW(hwnd, kTcmGetItemRect, static_cast<WPARAM>(i), reinterpret_cast<LPARAM>(&trc))) continue;
                bool active = (i == curSel);
                bool hover = (!active) && PtInRect(&trc, pt);

                RECT drawRc = trc;
                if (active) {
                    drawRc.top = (drawRc.top > 0) ? (drawRc.top - 1) : 0;
                    drawRc.bottom = borderRc.top + 2;
                    fillSolid(memDc, drawRc, kBgSurface);
                    RECT accRc{drawRc.left, drawRc.top, drawRc.right, drawRc.top + 2};
                    fillSolid(memDc, accRc, kAccent);
                    RECT lEdge{drawRc.left, drawRc.top, drawRc.left + 1, borderRc.top + 1};
                    RECT rEdge{drawRc.right - 1, drawRc.top, drawRc.right, borderRc.top + 1};
                    fillSolid(memDc, lEdge, kBorder);
                    fillSolid(memDc, rEdge, kBorder);
                } else {
                    drawRc.bottom = borderRc.top;
                    fillSolid(memDc, drawRc, hover ? kBgHover : kBgWindow);
                    RECT sepRc{drawRc.right - 1, drawRc.top + 5, drawRc.right, drawRc.bottom - 5};
                    fillSolid(memDc, sepRc, kBorder);
                }

                wchar_t txt[256] = {};
                TcItemW item{};
                item.mask = kTcifText;
                item.pszText = txt;
                item.cchTextMax = 255;
                SendMessageW(hwnd, kTcmGetItemW, static_cast<WPARAM>(i), reinterpret_cast<LPARAM>(&item));

                HFONT useFont = (active && boldFont) ? boldFont : normFont;
                HGDIOBJ oldFont = useFont ? SelectObject(memDc, useFont) : nullptr;
                SetTextColor(memDc, active ? kText : kTextMuted);
                RECT textRc{drawRc.left + 4, drawRc.top + (active ? 3 : 1), drawRc.right - 4, borderRc.top};
                DrawTextW(memDc, txt, -1, &textRc, DT_CENTER | DT_VCENTER | DT_SINGLELINE | DT_END_ELLIPSIS);
                if (oldFont) SelectObject(memDc, oldFont);
            }

            if (boldFont) DeleteObject(boldFont);
            if (normFont) DeleteObject(normFont);
            BitBlt(hdc, 0, 0, w, h, memDc, 0, 0, SRCCOPY);
            SelectObject(memDc, oldBmp);
            DeleteObject(bmp);
            DeleteDC(memDc);
        }
        EndPaint(hwnd, &ps);
        return 0;
    }
    case WM_NCDESTROY:
        if (cc.remove) cc.remove(hwnd, &pageControlProc, id);
        break;
    default:
        break;
    }
    return cc.defProc(hwnd, msg, wp, lp);
}

inline LRESULT CALLBACK statusBarProc(HWND hwnd, UINT msg, WPARAM wp, LPARAM lp,
                                      UINT_PTR id, DWORD_PTR ref) {
    (void)ref;
    const auto &cc = ComCtlApi::get();
    switch (msg) {
    case WM_ERASEBKGND:
        return 1;
    case WM_PAINT: {
        PAINTSTRUCT ps{};
        HDC hdc = BeginPaint(hwnd, &ps);
        RECT rc{};
        GetClientRect(hwnd, &rc);
        int w = rc.right - rc.left;
        int h = rc.bottom - rc.top;
        if (hdc && w > 0 && h > 0) {
            HDC memDc = CreateCompatibleDC(hdc);
            HBITMAP bmp = CreateCompatibleBitmap(hdc, w, h);
            HGDIOBJ oldBmp = SelectObject(memDc, bmp);

            // Let LCL's TWin32WSStatusBar.DoUpdate flush pending panel texts/widths into msctls_statusbar32.
            cc.defProc(hwnd, WM_PAINT, reinterpret_cast<WPARAM>(memDc), 0);

            fillSolid(memDc, rc, kBgWindow);
            RECT topLine{0, 0, w, 1};
            fillSolid(memDc, topLine, kBorder);

            HFONT font = createUiFont(false);
            HGDIOBJ oldFont = font ? SelectObject(memDc, font) : nullptr;
            SetBkMode(memDc, TRANSPARENT);
            SetTextColor(memDc, kTextMuted);

            BOOL simple = static_cast<BOOL>(SendMessageW(hwnd, kSbIsSimple, 0, 0));
            if (simple) {
                LRESULT len = SendMessageW(hwnd, kSbGetTextLenW, 255, 0) & 0xFFFF;
                std::wstring txt(static_cast<size_t>(len + 1), L'\0');
                SendMessageW(hwnd, kSbGetTextW, 255, reinterpret_cast<LPARAM>(&txt[0]));
                RECT trc{8, 1, w - 8, h};
                DrawTextW(memDc, txt.c_str(), -1, &trc, DT_LEFT | DT_VCENTER | DT_SINGLELINE | DT_END_ELLIPSIS);
            } else {
                int parts = static_cast<int>(SendMessageW(hwnd, kSbGetParts, 0, 0));
                for (int i = 0; i < parts; ++i) {
                    RECT prc{};
                    if (!SendMessageW(hwnd, kSbGetRect, static_cast<WPARAM>(i), reinterpret_cast<LPARAM>(&prc))) continue;
                    LRESULT len = SendMessageW(hwnd, kSbGetTextLenW, static_cast<WPARAM>(i), 0) & 0xFFFF;
                    std::wstring txt(static_cast<size_t>(len + 1), L'\0');
                    SendMessageW(hwnd, kSbGetTextW, static_cast<WPARAM>(i), reinterpret_cast<LPARAM>(&txt[0]));
                    RECT trc{prc.left + 8, prc.top + 1, prc.right - 6, prc.bottom};
                    DrawTextW(memDc, txt.c_str(), -1, &trc, DT_LEFT | DT_VCENTER | DT_SINGLELINE | DT_END_ELLIPSIS);
                    if (i > 0) {
                        RECT divRc{prc.left, 4, prc.left + 1, h - 4};
                        fillSolid(memDc, divRc, kBorder);
                    }
                }
            }

            if (oldFont) SelectObject(memDc, oldFont);
            if (font) DeleteObject(font);
            BitBlt(hdc, 0, 0, w, h, memDc, 0, 0, SRCCOPY);
            SelectObject(memDc, oldBmp);
            DeleteObject(bmp);
            DeleteDC(memDc);
        }
        EndPaint(hwnd, &ps);
        return 0;
    }
    case WM_NCDESTROY:
        if (cc.remove) cc.remove(hwnd, &statusBarProc, id);
        break;
    default:
        break;
    }
    return cc.defProc(hwnd, msg, wp, lp);
}

inline LRESULT CALLBACK darkBorderProc(HWND hwnd, UINT msg, WPARAM wp, LPARAM lp,
                                       UINT_PTR id, DWORD_PTR ref) {
    (void)ref;
    const auto &cc = ComCtlApi::get();
    switch (msg) {
    case WM_NCPAINT: {
        LRESULT r = cc.defProc(hwnd, msg, wp, lp);
        HDC hdc = GetWindowDC(hwnd);
        if (hdc) {
            RECT rc{};
            GetWindowRect(hwnd, &rc);
            int w = rc.right - rc.left;
            int h = rc.bottom - rc.top;
            if (w > 2 && h > 2) {
                HGDIOBJ oldBr = SelectObject(hdc, GetStockObject(NULL_BRUSH));
                HPEN outerPen = CreatePen(PS_SOLID, 1, kBorder);
                HGDIOBJ oldPen = SelectObject(hdc, outerPen);
                Rectangle(hdc, 0, 0, w, h);
                HPEN innerPen = CreatePen(PS_SOLID, 1, kBgEditor);
                SelectObject(hdc, innerPen);
                Rectangle(hdc, 1, 1, w - 1, h - 1);
                SelectObject(hdc, oldPen);
                SelectObject(hdc, oldBr);
                DeleteObject(outerPen);
                DeleteObject(innerPen);
                LONG style = GetWindowLongW(hwnd, GWL_STYLE);
                if ((style & WS_HSCROLL) && (style & WS_VSCROLL)) {
                    int vsW = GetSystemMetrics(SM_CXVSCROLL);
                    int hsH = GetSystemMetrics(SM_CYHSCROLL);
                    RECT corner{w - vsW - 2, h - hsH - 2, w - 1, h - 1};
                    if (corner.left > 0 && corner.top > 0) {
                        fillSolid(hdc, corner, kBgEditor);
                    }
                }
            }
            ReleaseDC(hwnd, hdc);
        }
        return r;
    }
    case WM_NCDESTROY:
        if (cc.remove) cc.remove(hwnd, &darkBorderProc, id);
        break;
    default:
        break;
    }
    return cc.defProc(hwnd, msg, wp, lp);
}

inline LRESULT CALLBACK splitterProc(HWND hwnd, UINT msg, WPARAM wp, LPARAM lp,
                                     UINT_PTR id, DWORD_PTR ref) {
    (void)ref;
    const auto &cc = ComCtlApi::get();
    switch (msg) {
    case WM_ERASEBKGND:
        return 1;
    case WM_PAINT: {
        PAINTSTRUCT ps{};
        HDC hdc = BeginPaint(hwnd, &ps);
        RECT rc{};
        GetClientRect(hwnd, &rc);
        if (hdc) {
            fillSolid(hdc, rc, kBgWindow);
            int w = rc.right - rc.left;
            int h = rc.bottom - rc.top;
            if (w >= h) {
                int cy = h / 2;
                int cx = w / 2;
                RECT grip{cx - 12, cy, cx + 12, cy + 1};
                fillSolid(hdc, grip, kBorder);
            } else {
                int cx = w / 2;
                int cy = h / 2;
                RECT grip{cx, cy - 12, cx + 1, cy + 12};
                fillSolid(hdc, grip, kBorder);
            }
        }
        EndPaint(hwnd, &ps);
        return 0;
    }
    case WM_NCDESTROY:
        if (cc.remove) cc.remove(hwnd, &splitterProc, id);
        break;
    default:
        break;
    }
    return cc.defProc(hwnd, msg, wp, lp);
}

inline LRESULT CALLBACK headerProc(HWND hwnd, UINT msg, WPARAM wp, LPARAM lp,
                                   UINT_PTR id, DWORD_PTR ref) {
    (void)ref;
    const auto &cc = ComCtlApi::get();
    switch (msg) {
    case WM_ERASEBKGND:
        return 1;
    case WM_PAINT: {
        PAINTSTRUCT ps{};
        HDC hdc = BeginPaint(hwnd, &ps);
        RECT rc{};
        GetClientRect(hwnd, &rc);
        int w = rc.right - rc.left;
        int h = rc.bottom - rc.top;
        if (hdc && w > 0 && h > 0) {
            HDC memDc = CreateCompatibleDC(hdc);
            HBITMAP bmp = CreateCompatibleBitmap(hdc, w, h);
            HGDIOBJ oldBmp = SelectObject(memDc, bmp);

            fillSolid(memDc, rc, kBgSurface);
            RECT btm{0, h - 1, w, h};
            fillSolid(memDc, btm, kBorder);

            HFONT font = createUiFont(false);
            HGDIOBJ oldFont = font ? SelectObject(memDc, font) : nullptr;
            SetBkMode(memDc, TRANSPARENT);
            SetTextColor(memDc, kText);

            int cnt = static_cast<int>(SendMessageW(hwnd, kHdmGetItemCount, 0, 0));
            for (int i = 0; i < cnt; ++i) {
                RECT irc{};
                if (!SendMessageW(hwnd, kHdmGetItemRect, static_cast<WPARAM>(i), reinterpret_cast<LPARAM>(&irc))) continue;
                wchar_t txt[256] = {};
                HdItemW hi{};
                hi.mask = kHdiText | kHdiFormat;
                hi.pszText = txt;
                hi.cchTextMax = 255;
                SendMessageW(hwnd, kHdmGetItemW, static_cast<WPARAM>(i), reinterpret_cast<LPARAM>(&hi));
                RECT trc{irc.left + 8, irc.top, irc.right - 6, irc.bottom - 1};
                DrawTextW(memDc, txt, -1, &trc, DT_LEFT | DT_VCENTER | DT_SINGLELINE | DT_END_ELLIPSIS);
                RECT divRc{irc.right - 1, irc.top + 3, irc.right, irc.bottom - 4};
                fillSolid(memDc, divRc, kBorder);
            }

            if (oldFont) SelectObject(memDc, oldFont);
            if (font) DeleteObject(font);
            BitBlt(hdc, 0, 0, w, h, memDc, 0, 0, SRCCOPY);
            SelectObject(memDc, oldBmp);
            DeleteObject(bmp);
            DeleteDC(memDc);
        }
        EndPaint(hwnd, &ps);
        return 0;
    }
    case WM_NCDESTROY:
        if (cc.remove) cc.remove(hwnd, &headerProc, id);
        break;
    default:
        break;
    }
    return cc.defProc(hwnd, msg, wp, lp);
}

inline LRESULT CALLBACK tabSheetProc(HWND hwnd, UINT msg, WPARAM wp, LPARAM lp,
                                     UINT_PTR id, DWORD_PTR ref) {
    (void)ref;
    const auto &cc = ComCtlApi::get();
    switch (msg) {
    case WM_ERASEBKGND: {
        HDC hdc = reinterpret_cast<HDC>(wp);
        if (hdc) {
            RECT rc{};
            GetClientRect(hwnd, &rc);
            fillSolid(hdc, rc, kBgSurface);
            return 1;
        }
        break;
    }
    case WM_PAINT: {
        PAINTSTRUCT ps{};
        HDC hdc = BeginPaint(hwnd, &ps);
        if (hdc) {
            fillSolid(hdc, ps.rcPaint, kBgSurface);
        }
        EndPaint(hwnd, &ps);
        return 0;
    }
    case WM_PRINTCLIENT: {
        HDC hdc = reinterpret_cast<HDC>(wp);
        if (hdc) {
            RECT rc{};
            GetClientRect(hwnd, &rc);
            fillSolid(hdc, rc, kBgSurface);
        }
        return 0;
    }
    case WM_NCDESTROY:
        if (cc.remove) cc.remove(hwnd, &tabSheetProc, id);
        break;
    default:
        break;
    }
    return cc.defProc(hwnd, msg, wp, lp);
}

inline LRESULT CALLBACK progressBarProc(HWND hwnd, UINT msg, WPARAM wp, LPARAM lp,
                                        UINT_PTR id, DWORD_PTR ref) {
    (void)ref;
    const auto &cc = ComCtlApi::get();
    switch (msg) {
    case WM_ERASEBKGND:
        return 1;
    case WM_PAINT: {
        PAINTSTRUCT ps{};
        HDC hdc = BeginPaint(hwnd, &ps);
        RECT rc{};
        GetClientRect(hwnd, &rc);
        int w = rc.right - rc.left;
        int h = rc.bottom - rc.top;
        if (hdc && w > 0 && h > 0) {
            HDC memDc = CreateCompatibleDC(hdc);
            HBITMAP bmp = CreateCompatibleBitmap(hdc, w, h);
            HGDIOBJ oldBmp = SelectObject(memDc, bmp);

            fillSolid(memDc, rc, kBgWindow);
            HBRUSH trackBr = CreateSolidBrush(kBgSurface);
            HPEN trackPen = CreatePen(PS_SOLID, 1, kBorder);
            HGDIOBJ oldBr = SelectObject(memDc, trackBr);
            HGDIOBJ oldPen = SelectObject(memDc, trackPen);
            RoundRect(memDc, 0, 0, w, h, 6, 6);
            SelectObject(memDc, oldPen);
            SelectObject(memDc, oldBr);
            DeleteObject(trackPen);
            DeleteObject(trackBr);

            int minV = static_cast<int>(SendMessageW(hwnd, kPbmGetRange, TRUE, 0));
            int maxV = static_cast<int>(SendMessageW(hwnd, kPbmGetRange, FALSE, 0));
            int posV = static_cast<int>(SendMessageW(hwnd, kPbmGetPos, 0, 0));
            if (maxV > minV && posV > minV) {
                double frac = static_cast<double>(posV - minV) / static_cast<double>(maxV - minV);
                if (frac > 1.0) frac = 1.0;
                int fillW = static_cast<int>((w - 2) * frac);
                if (fillW > 2) {
                    HBRUSH fillBr = CreateSolidBrush(kAccent);
                    HPEN fillPen = CreatePen(PS_SOLID, 1, kAccent);
                    HGDIOBJ ob2 = SelectObject(memDc, fillBr);
                    HGDIOBJ op2 = SelectObject(memDc, fillPen);
                    RoundRect(memDc, 1, 1, 1 + fillW, h - 1, 5, 5);
                    SelectObject(memDc, op2);
                    SelectObject(memDc, ob2);
                    DeleteObject(fillPen);
                    DeleteObject(fillBr);
                }
            }

            BitBlt(hdc, 0, 0, w, h, memDc, 0, 0, SRCCOPY);
            SelectObject(memDc, oldBmp);
            DeleteObject(bmp);
            DeleteDC(memDc);
        }
        EndPaint(hwnd, &ps);
        return 0;
    }
    case WM_NCDESTROY:
        if (cc.remove) cc.remove(hwnd, &progressBarProc, id);
        break;
    default:
        break;
    }
    return cc.defProc(hwnd, msg, wp, lp);
}

inline void setAppDarkMode(bool enable) noexcept {
    const auto &ux = UxThemeApi::get();
    if (ux.setPreferredAppMode) {
        ux.setPreferredAppMode(enable ? 2 /* ForceDark */ : 0 /* Default */);
    }
    if (ux.flushMenuThemes) {
        ux.flushMenuThemes();
    }
}

inline void applyControlSubclass(HWND hwnd, const std::string &cls, LazHandle node, bool enable) noexcept {
    if (!hwnd || !IsWindow(hwnd)) return;
    const auto &cc = ComCtlApi::get();
    const auto &ux = UxThemeApi::get();
    if (ux.allowDarkForWindow) {
        ux.allowDarkForWindow(hwnd, enable ? TRUE : FALSE);
    }
    if (ux.setWindowTheme) {
        if (cls == "TComboBox" || cls == "TComboBoxEx" || cls == "TColorBox") {
            ux.setWindowTheme(hwnd, enable ? L"DarkMode_CFD" : nullptr, nullptr);
        } else if (cls == "TGroupBox") {
            ux.setWindowTheme(hwnd, enable ? L"" : nullptr, enable ? L"" : nullptr);
        } else {
            ux.setWindowTheme(hwnd, enable ? L"DarkMode_Explorer" : nullptr, nullptr);
        }
    }

    if (!cc.set || !cc.remove) return;

    auto setOrRemove = [&](SubclassProcFn proc, UINT_PTR subId, DWORD_PTR ref) {
        if (enable) {
            cc.set(hwnd, proc, subId, ref);
        } else {
            cc.remove(hwnd, proc, subId);
        }
    };

    if (cls == "TForm") {
        setOrRemove(&formProc, kSubForm, 0);
    } else if (cls == "TToolBar") {
        setOrRemove(&toolBarProc, kSubToolBar, reinterpret_cast<DWORD_PTR>(node));
    } else if (cls == "TPageControl" || cls == "TTabControl") {
        setOrRemove(&pageControlProc, kSubPageControl, 0);
        SendMessageW(hwnd, 0x132Bu /* TCM_SETPADDING */, 0,
                     enable ? MAKELPARAM(12, 5) : MAKELPARAM(6, 3));
        SendMessageW(hwnd, 0x1329u /* TCM_SETITEMSIZE */, 0,
                     enable ? MAKELPARAM(0, 28) : MAKELPARAM(0, 0));
        SetWindowPos(hwnd, nullptr, 0, 0, 0, 0,
                     SWP_NOMOVE | SWP_NOSIZE | SWP_NOZORDER | SWP_NOACTIVATE | SWP_FRAMECHANGED);
    } else if (cls == "TTabSheet") {
        setOrRemove(&tabSheetProc, kSubTabSheet, 0);
    } else if (cls == "TStatusBar") {
        setOrRemove(&statusBarProc, kSubStatusBar, 0);
    } else if (cls == "TSplitter") {
        setOrRemove(&splitterProc, kSubSplitter, 0);
    } else if (cls == "TProgressBar") {
        setOrRemove(&progressBarProc, kSubProgressBar, 0);
    } else if (cls == "TTreeView" || cls == "TShellTreeView" || cls == "TMemo" || cls == "TEdit" ||
               cls == "TLabeledEdit" || cls == "TMaskEdit" || cls == "TListBox" || cls == "TCheckListBox" ||
               cls == "TStringGrid" || cls == "TDrawGrid" || cls == "TValueListEditor" ||
               cls == "TListView" || cls == "TShellListView") {
        setOrRemove(&darkBorderProc, kSubDarkBorder, 0);
        if (!enable) {
            SetWindowPos(hwnd, nullptr, 0, 0, 0, 0,
                         SWP_NOMOVE | SWP_NOSIZE | SWP_NOZORDER | SWP_NOACTIVATE | SWP_FRAMECHANGED);
        }
        if (cls == "TListView" || cls == "TShellListView") {
            if (enable) {
                SendMessageW(hwnd, kLvmSetBkColor, 0, static_cast<LPARAM>(kBgEditor));
                SendMessageW(hwnd, kLvmSetTextBkColor, 0, static_cast<LPARAM>(kBgEditor));
                SendMessageW(hwnd, kLvmSetTextColor, 0, static_cast<LPARAM>(kText));
            } else {
                SendMessageW(hwnd, kLvmSetBkColor, 0, static_cast<LPARAM>(GetSysColor(COLOR_WINDOW)));
                SendMessageW(hwnd, kLvmSetTextBkColor, 0, static_cast<LPARAM>(GetSysColor(COLOR_WINDOW)));
                SendMessageW(hwnd, kLvmSetTextColor, 0, static_cast<LPARAM>(GetSysColor(COLOR_WINDOWTEXT)));
            }
            HWND hdr = reinterpret_cast<HWND>(SendMessageW(hwnd, kLvmGetHeader, 0, 0));
            if (hdr && IsWindow(hdr)) {
                if (enable) cc.set(hdr, &headerProc, kSubHeader, 0);
                else cc.remove(hdr, &headerProc, kSubHeader);
            }
        }
    }
}

} // namespace win32dark
} // namespace detail
#endif

// ============================================================================
// Form & Application
// ============================================================================
class Form : public WinControlBase<Form> {
public:
    using WinControlBase::WinControlBase;

    static Form create(LazHandle owner) {
        return Form(LAZ_INVOKE(laz_create, "TForm", owner));
    }
    static Owned<Form> createStandalone() {
        return Owned<Form>(LAZ_INVOKE(laz_create, "TForm", nullptr));
    }

    Form &clientSize(int32_t w, int32_t h) { LAZ_INVOKE(laz_set_client_size, h_, w, h); return *this; }
    int32_t clientWidth() const { int32_t w = 0, h = 0; LAZ_INVOKE(laz_get_client_size, h_, &w, &h); return w; }
    int32_t clientHeight() const { int32_t w = 0, h = 0; LAZ_INVOKE(laz_get_client_size, h_, &w, &h); return h; }
    int32_t pixelsPerInch() const {
        return hasProp("PixelsPerInch") ? static_cast<int32_t>(getInt("PixelsPerInch")) : 96;
    }
    Form &center() { return setStr("Position", "poScreenCenter"); }
    Form &borderStyle(const std::string &bs) { return setStr("BorderStyle", bs); }
    Form &menu(LazHandle mainMenu) { return setObj("Menu", mainMenu); }
    Form &allowDropFiles(bool v) { return setBool("AllowDropFiles", v); }

    int32_t showModal() { return LAZ_INVOKE(laz_form_show_modal, h_); }
    Form &close() { LAZ_INVOKE(laz_form_close, h_); return *this; }

    // Windows 10 (1809+) / Windows 11 native dark title bar via DwmSetWindowAttribute.
    // Safe no-op on Linux / older Windows.
    Form &darkTitleBar(bool enable = true) {
#ifdef _WIN32
        HWND wnd = this->hwnd();
        if (wnd) {
            HMODULE dwm = GetModuleHandleA("dwmapi.dll");
            if (!dwm) dwm = LoadLibraryA("dwmapi.dll");
            if (dwm) {
                using DwmSetFn = HRESULT (WINAPI *)(HWND, DWORD, LPCVOID, DWORD);
                auto setAttr = reinterpret_cast<DwmSetFn>(reinterpret_cast<void *>(GetProcAddress(dwm, "DwmSetWindowAttribute")));
                if (setAttr) {
                    BOOL on = enable ? TRUE : FALSE;
                    if (FAILED(setAttr(wnd, 20u /* DWMWA_USE_IMMERSIVE_DARK_MODE */, &on, sizeof(on)))) {
                        setAttr(wnd, 19u /* Win10 1809/1903 fallback */, &on, sizeof(on));
                    }
                    DWORD capColor = enable ? 0x0026201Eu : 0xFFFFFFFFu /* DWMWA_COLOR_DEFAULT */;
                    setAttr(wnd, 35u /* DWMWA_CAPTION_COLOR */, &capColor, sizeof(capColor));
                    DWORD borderColor = enable ? 0x004C3F3Au : 0xFFFFFFFFu /* DWMWA_COLOR_DEFAULT */;
                    setAttr(wnd, 34u /* DWMWA_BORDER_COLOR */, &borderColor, sizeof(borderColor));
                }
            }
            SetWindowPos(wnd, nullptr, 0, 0, 0, 0,
                         SWP_NOMOVE | SWP_NOSIZE | SWP_NOZORDER | SWP_NOACTIVATE | SWP_FRAMECHANGED);
        }
#else
        (void)enable;
#endif
        return *this;
    }

    // Applies a coordinated dark (or restored system light) theme across this Form and
    // its child control tree: native Win32 dark chrome on Windows, Qt5/Qt6 dark stylesheet
    // on Linux, and Apple Dark Aqua NSAppearance on macOS Cocoa.
    Form &applyDarkTheme(bool enable = true) {
#ifdef _WIN32
        detail::win32dark::setAppDarkMode(enable);
#else
        LAZ_INVOKE(laz_prop_set_str, nullptr, "__laz_dark_theme", enable ? "1" : "0");
#endif
        darkTitleBar(enable);
#ifdef __APPLE__
        // macOS Cocoa NSAppearanceNameDarkAqua natively themes all system controls;
        // only synchronize custom-drawn LCL grid/tree colors to match Dark Aqua.
        const uint32_t bgInput   = enable ? colorRgb(30, 32, 38)    : 0x20000000u /* clDefault */;
        const uint32_t bgSurface = enable ? colorRgb(44, 46, 54)    : 0x20000000u /* clDefault */;
        const uint32_t fgText    = enable ? colorRgb(236, 238, 244) : 0x20000000u /* clDefault */;
        std::function<void(LazHandle)> styleCocoa;
        styleCocoa = [&](LazHandle node) -> void {
            if (!node) return;
            std::string cls = detail::copyStr(LAZ_INVOKE(laz_class_name, node));
            if (cls == "TToolBar") {
                if (LAZ_INVOKE(laz_prop_exists, node, "EdgeBorders")) {
                    LAZ_INVOKE(laz_prop_set_str, node, "EdgeBorders", enable ? "[]" : "[ebTop]");
                }
            }
            if (cls == "TStringGrid" || cls == "TDrawGrid" || cls == "TValueListEditor") {
                if (LAZ_INVOKE(laz_prop_exists, node, "Color")) LAZ_INVOKE(laz_prop_set_int, node, "Color", enable ? bgInput : 0x80000005u /* clWindow */);
                if (LAZ_INVOKE(laz_prop_exists, node, "FixedColor")) LAZ_INVOKE(laz_prop_set_int, node, "FixedColor", enable ? bgSurface : 0x8000000Fu /* clBtnFace */);
                if (LAZ_INVOKE(laz_prop_exists, node, "GridLineColor")) LAZ_INVOKE(laz_prop_set_int, node, "GridLineColor", enable ? colorRgb(64, 68, 78) : 0x00C0C0C0u /* clSilver */);
                if (LAZ_INVOKE(laz_prop_exists, node, "Font.Color")) LAZ_INVOKE(laz_prop_set_int, node, "Font.Color", fgText);
                if (LAZ_INVOKE(laz_prop_exists, node, "TitleFont.Color")) LAZ_INVOKE(laz_prop_set_int, node, "TitleFont.Color", fgText);
                if (LAZ_INVOKE(laz_prop_exists, node, "Flat")) LAZ_INVOKE(laz_prop_set_int, node, "Flat", enable ? 1 : 0);
            }
            if (LAZ_INVOKE(laz_inherits_from, node, "TWinControl")) {
                int32_t n = LAZ_INVOKE(laz_control_count, node);
                for (int32_t i = 0; i < n; ++i) styleCocoa(LAZ_INVOKE(laz_control_at, node, i));
            }
        };
        styleCocoa(h_);
        invalidate();
        return *this;
#else
        const uint32_t bgWindow  = enable ? colorRgb(30, 32, 38)    : 0x20000000u /* clDefault */;
        const uint32_t bgSurface = enable ? colorRgb(38, 41, 49)    : 0x20000000u /* clDefault */;
        const uint32_t bgInput   = enable ? colorRgb(24, 26, 32)    : 0x20000000u /* clDefault */;
        const uint32_t fgText    = enable ? colorRgb(228, 231, 238) : 0x20000000u /* clDefault */;

        std::function<void(LazHandle)> styleTree;
        styleTree = [&](LazHandle node) -> void {
            if (!node) return;
            std::string cls = detail::copyStr(LAZ_INVOKE(laz_class_name, node));
            bool isSpin = (cls == "TSpinEdit" || cls == "TFloatSpinEdit");
            bool isInput = (cls == "TEdit" || cls == "TMemo" || cls == "TComboBox" || cls == "TListBox" ||
                            cls == "TCheckListBox" || isSpin ||
                            cls == "TLabeledEdit" || cls == "TMaskEdit" || cls == "TTreeView" ||
                            cls == "TShellTreeView" || cls == "TListView" || cls == "TShellListView" ||
                            cls == "TStringGrid" || cls == "TDrawGrid" || cls == "TValueListEditor");
            bool isSurface = (cls == "TTabSheet" || cls == "TGroupBox");
            bool isWindow  = (cls == "TForm" || cls == "TFrame" || cls == "TPanel" || cls == "TScrollBox" ||
                              cls == "TPageControl" || cls == "TTabControl" || cls == "TRadioGroup" ||
                              cls == "TCheckGroup" || cls == "TToolBar" || cls == "TSplitter" ||
                              cls == "TStatusBar");

            if (isInput || isSurface || isWindow) {
                if (LAZ_INVOKE(laz_prop_exists, node, "Color")) {
                    uint32_t col = isInput ? bgInput : (isSurface ? bgSurface : bgWindow);
                    if (!enable && cls == "TToolBar") {
                        col = 0x8000000Fu /* clBtnFace */;
                    } else if (!enable && (isSpin || cls == "TStringGrid" || cls == "TDrawGrid" || cls == "TValueListEditor")) {
                        col = 0x80000005u /* clWindow */;
                    }
                    LAZ_INVOKE(laz_prop_set_int, node, "Color", col);
                }
            }
            if (LAZ_INVOKE(laz_prop_exists, node, "Font.Color")) {
                LAZ_INVOKE(laz_prop_set_int, node, "Font.Color", fgText);
            }
            if (cls == "TTreeView" || cls == "TShellTreeView") {
                if (LAZ_INVOKE(laz_prop_exists, node, "BackgroundColor")) {
                    LAZ_INVOKE(laz_prop_set_int, node, "BackgroundColor", enable ? bgInput : 0x80000005u /* clWindow */);
                }
                if (LAZ_INVOKE(laz_prop_exists, node, "TreeLineColor")) {
                    LAZ_INVOKE(laz_prop_set_int, node, "TreeLineColor", enable ? colorRgb(72, 78, 94) : 0x80000010u /* clBtnShadow */);
                }
                if (LAZ_INVOKE(laz_prop_exists, node, "ExpandSignColor")) {
                    LAZ_INVOKE(laz_prop_set_int, node, "ExpandSignColor", enable ? colorRgb(158, 165, 180) : 0x80000010u /* clBtnShadow */);
                }
                if (LAZ_INVOKE(laz_prop_exists, node, "SelectionColor")) {
                    LAZ_INVOKE(laz_prop_set_int, node, "SelectionColor", enable ? colorRgb(45, 92, 156) : 0x8000000Du /* clHighlight */);
                }
                if (LAZ_INVOKE(laz_prop_exists, node, "Options")) {
                    std::string opts = detail::copyStr(LAZ_INVOKE(laz_prop_get_str, node, "Options"));
                    if (enable) {
                        size_t pos = opts.find("tvoThemedDraw");
                        if (pos != std::string::npos) {
                            size_t end = pos + 13;
                            if (end < opts.size() && opts[end] == ',') ++end;
                            else if (pos > 0 && opts[pos - 1] == ',') --pos;
                            opts.erase(pos, end - pos);
                            LAZ_INVOKE(laz_prop_set_str, node, "Options", opts.c_str());
                        }
                    } else if (opts.find("tvoThemedDraw") == std::string::npos && !opts.empty() && opts.back() == ']') {
                        std::string ins = (opts.size() > 2) ? ",tvoThemedDraw]" : "tvoThemedDraw]";
                        opts.replace(opts.size() - 1, 1, ins);
                        LAZ_INVOKE(laz_prop_set_str, node, "Options", opts.c_str());
                    }
                }
            }
            if (cls == "TToolBar") {
                if (LAZ_INVOKE(laz_prop_exists, node, "EdgeBorders")) {
                    LAZ_INVOKE(laz_prop_set_str, node, "EdgeBorders", enable ? "[]" : "[ebTop]");
                }
            }
            if (cls == "TStringGrid" || cls == "TDrawGrid" || cls == "TValueListEditor") {
                if (LAZ_INVOKE(laz_prop_exists, node, "FixedColor")) {
                    LAZ_INVOKE(laz_prop_set_int, node, "FixedColor", enable ? bgSurface : 0x8000000Fu /* clBtnFace */);
                }
                if (LAZ_INVOKE(laz_prop_exists, node, "GridLineColor")) {
                    LAZ_INVOKE(laz_prop_set_int, node, "GridLineColor", enable ? colorRgb(56, 61, 74) : 0x00C0C0C0u /* clSilver */);
                }
                if (LAZ_INVOKE(laz_prop_exists, node, "SelectedColor")) {
                    LAZ_INVOKE(laz_prop_set_int, node, "SelectedColor", enable ? colorRgb(45, 92, 156) : 0x8000000Du /* clHighlight */);
                }
                if (LAZ_INVOKE(laz_prop_exists, node, "TitleFont.Color")) {
                    LAZ_INVOKE(laz_prop_set_int, node, "TitleFont.Color", fgText);
                }
                if (LAZ_INVOKE(laz_prop_exists, node, "Flat")) {
                    LAZ_INVOKE(laz_prop_set_int, node, "Flat", enable ? 1 : 0);
                }
            }
#ifdef _WIN32
            if (LAZ_INVOKE(laz_inherits_from, node, "TWinControl")) {
                HWND cw = reinterpret_cast<HWND>(LAZ_INVOKE(laz_get_hwnd, node));
                detail::win32dark::applyControlSubclass(cw, cls, node, enable);
            }
#endif
            if (LAZ_INVOKE(laz_inherits_from, node, "TWinControl")) {
                int32_t n = LAZ_INVOKE(laz_control_count, node);
                for (int32_t i = 0; i < n; ++i) {
                    styleTree(LAZ_INVOKE(laz_control_at, node, i));
                }
            }
        };
        styleTree(h_);
#ifdef _WIN32
        HWND rootHwnd = this->hwnd();
        if (rootHwnd && IsWindow(rootHwnd)) {
            RedrawWindow(rootHwnd, nullptr, nullptr,
                         RDW_INVALIDATE | RDW_ERASE | RDW_FRAME | RDW_ALLCHILDREN | RDW_UPDATENOW);
        }
#endif
        invalidate();
        return *this;
#endif
    }

    // Natively loads BOTH pure text Lazarus .lfm files AND binary TPF0 form streams.
    LAZ_NODISCARD bool loadFromFile(const std::string &path) {
        return LAZ_INVOKE(laz_load_lfm_file, h_, path.c_str()) == LAZ_OK;
    }
    LAZ_NODISCARD bool loadFromMemory(const void *data, int32_t len) {
        return LAZ_INVOKE(laz_load_lfm_memory, h_, data, len) == LAZ_OK;
    }

    Form &onShow(std::function<void()> fn) { return onEvent("OnShow", std::move(fn)); }
    Form &onResize(std::function<void()> fn) { return onEvent("OnResize", std::move(fn)); }
    Form &onClose(std::function<void(LazHandle, int32_t &)> fn) {
        if (!fn) { LAZ_INVOKE(laz_on_close, h_, nullptr, nullptr, nullptr); return *this; }
        using Box = detail::CallbackBox<std::function<void(LazHandle, int32_t &)>>;
        struct Thunk {
            static void LAZ_CALL invoke(LazHandle s, int32_t *act, void *ud) {
                auto *b = static_cast<Box *>(ud);
                typename Box::Guard guard(b);
                int32_t localAct = act ? *act : 0;
                try { b->fn(s, localAct); }
                catch (const std::exception &ex) { detail::RuntimeState::get().reportException(ex); }
                catch (...) { detail::RuntimeState::get().reportException(std::runtime_error("unknown C++ exception in onClose callback")); }
                if (act) *act = localAct;
            }
        };
        std::unique_ptr<Box> box(new Box(std::move(fn)));
        LAZ_INVOKE(laz_on_close, h_, &Thunk::invoke, box.get(), &Box::destroy);
        box.release();
        return *this;
    }
    Form &onCloseQuery(std::function<void(LazHandle, bool &)> fn) {
        if (!fn) { LAZ_INVOKE(laz_on_close_query, h_, nullptr, nullptr, nullptr); return *this; }
        using Box = detail::CallbackBox<std::function<void(LazHandle, bool &)>>;
        struct Thunk {
            static void LAZ_CALL invoke(LazHandle s, int32_t *canClose, void *ud) {
                auto *b = static_cast<Box *>(ud);
                typename Box::Guard guard(b);
                bool flag = (canClose && *canClose != 0);
                try { b->fn(s, flag); }
                catch (const std::exception &ex) { detail::RuntimeState::get().reportException(ex); }
                catch (...) { detail::RuntimeState::get().reportException(std::runtime_error("unknown C++ exception in onCloseQuery callback")); }
                if (canClose) *canClose = flag ? 1 : 0;
            }
        };
        std::unique_ptr<Box> box(new Box(std::move(fn)));
        LAZ_INVOKE(laz_on_close_query, h_, &Thunk::invoke, box.get(), &Box::destroy);
        box.release();
        return *this;
    }
    Form &onDropFiles(std::function<void(const std::vector<std::string> &)> fn) {
        if (!fn) { LAZ_INVOKE(laz_on_drop_files, h_, nullptr, nullptr, nullptr); return *this; }
        using Box = detail::CallbackBox<std::function<void(const std::vector<std::string> &)>>;
        struct Thunk {
            static void LAZ_CALL invoke(LazHandle, const char **files, int32_t count, void *ud) {
                auto *b = static_cast<Box *>(ud);
                typename Box::Guard guard(b);
                std::vector<std::string> list;
                if (files && count > 0) {
                    list.reserve(static_cast<size_t>(count));
                    for (int32_t i = 0; i < count; ++i) list.push_back(detail::copyStr(files[i]));
                }
                try { b->fn(list); }
                catch (const std::exception &ex) { detail::RuntimeState::get().reportException(ex); }
                catch (...) { detail::RuntimeState::get().reportException(std::runtime_error("unknown C++ exception in onDropFiles callback")); }
            }
        };
        std::unique_ptr<Box> box(new Box(std::move(fn)));
        LAZ_INVOKE(laz_on_drop_files, h_, &Thunk::invoke, box.get(), &Box::destroy);
        box.release();
        return *this;
    }
};

class Application {
public:
    static Application instance() { return Application{}; }

    Application &initialize() { LAZ_INVOKE0(laz_app_init); return *this; }
    Application &title(const std::string &v) { LAZ_INVOKE(laz_app_set_title, v.c_str()); return *this; }
    std::string title() const { return detail::copyStr(LAZ_INVOKE0(laz_app_get_title)); }
    Form createForm() { return Form(LAZ_INVOKE0(laz_app_create_form)); }
    Form mainForm() const { return Form(LAZ_INVOKE0(laz_app_main_form)); }
    void run() { LAZ_INVOKE0(laz_app_run); }
    void terminate() { LAZ_INVOKE0(laz_app_terminate); }
    void processMessages() { LAZ_INVOKE0(laz_app_process_messages); }

    static void showMessage(const std::string &msg) { LAZ_INVOKE(laz_show_message, msg.c_str()); }
    static int32_t messageDlg(const std::string &msg, LazMsgDlgType t, uint32_t btnsMask) {
        return LAZ_INVOKE(laz_message_dlg, msg.c_str(), static_cast<int32_t>(t), btnsMask);
    }

    // Detects OS dark mode preference (Win10/11 AppsUseLightTheme; macOS AppleInterfaceStyle; GTK_THEME on Linux).
    static bool isSystemDarkMode() noexcept {
        try {
#ifdef _WIN32
            HMODULE adv = GetModuleHandleA("advapi32.dll");
            if (!adv) adv = LoadLibraryA("advapi32.dll");
            if (!adv) return false;
            using RegGetFn = LONG (WINAPI *)(HKEY, LPCSTR, LPCSTR, DWORD, LPDWORD, PVOID, LPDWORD);
            auto regGet = reinterpret_cast<RegGetFn>(reinterpret_cast<void *>(GetProcAddress(adv, "RegGetValueA")));
            if (!regGet) return false;
            DWORD val = 1, sz = sizeof(val);
            LONG rc = regGet(HKEY_CURRENT_USER,
                             "Software\\Microsoft\\Windows\\CurrentVersion\\Themes\\Personalize",
                             "AppsUseLightTheme", 0x00000010u /* RRF_RT_REG_DWORD */,
                             nullptr, &val, &sz);
            return (rc == 0) && (val == 0);
#elif defined(__APPLE__)
            FILE *fp = popen("defaults read -g AppleInterfaceStyle 2>/dev/null", "r");
            if (!fp) return false;
            char buf[64] = {};
            bool dark = false;
            if (std::fgets(buf, sizeof(buf), fp)) {
                std::string s(buf);
                for (char &c : s) c = static_cast<char>(std::tolower(static_cast<unsigned char>(c)));
                dark = (s.find("dark") != std::string::npos);
            }
            pclose(fp);
            return dark;
#else
            const char *env = std::getenv("GTK_THEME");
            if (!env || !*env) return false;
            std::string s(env);
            for (char &c : s) c = static_cast<char>(std::tolower(static_cast<unsigned char>(c)));
            return s.find("dark") != std::string::npos;
#endif
        } catch (...) {
            return false;
        }
    }
};

// ============================================================================
// Standard, Container, Data & Custom Controls
// ============================================================================
class Panel : public WinControlBase<Panel> {
public:
    using WinControlBase::WinControlBase;
    static Panel create(LazHandle owner, LazHandle parent = nullptr, const std::string &cap = "") {
        Panel w(LAZ_INVOKE(laz_create_control, "TPanel", owner, parent));
        if (!cap.empty()) w.caption(cap);
        return w;
    }
    Panel &bevelOuter(const std::string &v) { return setStr("BevelOuter", v); }
};

class GroupBox : public WinControlBase<GroupBox> {
public:
    using WinControlBase::WinControlBase;
    static GroupBox create(LazHandle owner, LazHandle parent = nullptr, const std::string &cap = "") {
        GroupBox w(LAZ_INVOKE(laz_create_control, "TGroupBox", owner, parent));
        if (!cap.empty()) w.caption(cap);
        return w;
    }
};

class ScrollBox : public WinControlBase<ScrollBox> {
public:
    using WinControlBase::WinControlBase;
    static ScrollBox create(LazHandle owner, LazHandle parent = nullptr) {
        return ScrollBox(LAZ_INVOKE(laz_create_control, "TScrollBox", owner, parent));
    }
};

class Splitter : public WinControlBase<Splitter> {
public:
    using WinControlBase::WinControlBase;
    static Splitter create(LazHandle owner, LazHandle parent = nullptr, LazAlign a = LAZ_AL_LEFT) {
        Splitter w(LAZ_INVOKE(laz_create_control, "TSplitter", owner, parent));
        w.align(a);
        return w;
    }
};

class TabSheet : public WinControlBase<TabSheet> {
public:
    using WinControlBase::WinControlBase;
};

class PageControl : public WinControlBase<PageControl> {
public:
    using WinControlBase::WinControlBase;
    static PageControl create(LazHandle owner, LazHandle parent = nullptr) {
        return PageControl(LAZ_INVOKE(laz_create_control, "TPageControl", owner, parent));
    }
    TabSheet addTab(const std::string &title) { return TabSheet(LAZ_INVOKE(laz_pc_add_tab, h_, title.c_str())); }
    int32_t pageCount() const { return LAZ_INVOKE(laz_pc_page_count, h_); }
    int32_t activePageIndex() const { return LAZ_INVOKE(laz_pc_get_active_index, h_); }
    PageControl &activePageIndex(int32_t i) { LAZ_INVOKE(laz_pc_set_active_index, h_, i); return *this; }
    int32_t tabIndex() const { return activePageIndex(); }
    PageControl &tabIndex(int32_t i) { return activePageIndex(i); }
    PageControl &onChange(std::function<void()> fn) { return onEvent("OnChange", std::move(fn)); }
};

class Label : public ControlBase<Label> {
public:
    using ControlBase::ControlBase;
    static Label create(LazHandle owner, LazHandle parent = nullptr, const std::string &cap = "") {
        Label w(LAZ_INVOKE(laz_create_control, "TLabel", owner, parent));
        if (!cap.empty()) w.caption(cap);
        return w;
    }
    Label &autoSize(bool v) { return setBool("AutoSize", v); }
    Label &wordWrap(bool v) { return setBool("WordWrap", v); }
};

class Button : public WinControlBase<Button> {
public:
    using WinControlBase::WinControlBase;
    static Button create(LazHandle owner, LazHandle parent = nullptr, const std::string &cap = "") {
        Button w(LAZ_INVOKE(laz_create_control, "TButton", owner, parent));
        if (!cap.empty()) w.caption(cap);
        return w;
    }
    Button &defaultButton(bool v) { return setBool("Default", v); }
    Button &cancelButton(bool v) { return setBool("Cancel", v); }
    Button &modalResult(int32_t mr) { return setInt("ModalResult", mr); }
    void click() { LAZ_INVOKE(laz_button_click, h_); }
};

class BitBtn : public WinControlBase<BitBtn> {
public:
    using WinControlBase::WinControlBase;
    static void ensureStaticRegistered() noexcept {
#ifdef LAZCPP_USE_STATIC
        ::laz::detail::ensureRegisteredNow(&::laz_reg_TBitBtn);
#endif
    }
#ifdef LAZCPP_USE_STATIC
    static constexpr LazStaticRegFn staticRegFn() noexcept { return &::laz_reg_TBitBtn; }
#endif
    static BitBtn create(LazHandle owner, LazHandle parent = nullptr, const std::string &cap = "") {
        ensureStaticRegistered();
        BitBtn w(LAZ_INVOKE(laz_create_control, "TBitBtn", owner, parent));
        if (!cap.empty()) w.caption(cap);
        return w;
    }
    BitBtn &modalResult(int32_t mr) { return setInt("ModalResult", mr); }
};

class Edit : public WinControlBase<Edit> {
public:
    using WinControlBase::WinControlBase;
    static Edit create(LazHandle owner, LazHandle parent = nullptr, const std::string &initial = "") {
        Edit w(LAZ_INVOKE(laz_create_control, "TEdit", owner, parent));
        w.text(initial);
        return w;
    }
    Edit &text(const std::string &v) { return setStr("Text", v); }
    std::string text() const { return getStr("Text"); }
    Edit &textHint(const std::string &v) { return setStr("TextHint", v); }
    Edit &readOnly(bool v) { return setBool("ReadOnly", v); }
    Edit &clear() { return text(""); }
    Edit &onChange(std::function<void()> fn) { return onEvent("OnChange", std::move(fn)); }
};

class Memo : public WinControlBase<Memo> {
public:
    using WinControlBase::WinControlBase;
    static Memo create(LazHandle owner, LazHandle parent = nullptr, const std::string &initial = "") {
        Memo w(LAZ_INVOKE(laz_create_control, "TMemo", owner, parent));
        w.clear();
        if (!initial.empty()) w.text(initial);
        return w;
    }
    Strings lines() const { return Strings(getObj("Lines")); }
    Memo &text(const std::string &v) { lines().text(v); return *this; }
    std::string text() const { return lines().text(); }
    Memo &append(const std::string &line) { lines().add(line); return *this; }
    Memo &clear() { lines().clear(); return *this; }
    Memo &readOnly(bool v) { return setBool("ReadOnly", v); }
    Memo &scrollBars(const std::string &sb) { return setStr("ScrollBars", sb); }
    Memo &onChange(std::function<void()> fn) { return onEvent("OnChange", std::move(fn)); }
};

class SpinEdit : public WinControlBase<SpinEdit> {
public:
    using WinControlBase::WinControlBase;
    static void ensureStaticRegistered() noexcept {
#ifdef LAZCPP_USE_STATIC
        ::laz::detail::ensureRegisteredNow(&::laz_reg_TSpinEdit);
#endif
    }
#ifdef LAZCPP_USE_STATIC
    static constexpr LazStaticRegFn staticRegFn() noexcept { return &::laz_reg_TSpinEdit; }
#endif
    static SpinEdit create(LazHandle owner, LazHandle parent = nullptr, int32_t initial = 0) {
        ensureStaticRegistered();
        SpinEdit w(LAZ_INVOKE(laz_create_control, "TSpinEdit", owner, parent));
        w.value(initial);
        return w;
    }
    SpinEdit &range(int32_t minV, int32_t maxV) { setInt("MinValue", minV); setInt("MaxValue", maxV); return *this; }
    SpinEdit &value(int32_t v) { return setInt("Value", v); }
    int32_t value() const { return static_cast<int32_t>(getInt("Value")); }
    SpinEdit &increment(int32_t step) { return setInt("Increment", step); }
    SpinEdit &onChange(std::function<void()> fn) { return onEvent("OnChange", std::move(fn)); }
};

class FloatSpinEdit : public WinControlBase<FloatSpinEdit> {
public:
    using WinControlBase::WinControlBase;
    static void ensureStaticRegistered() noexcept {
#ifdef LAZCPP_USE_STATIC
        ::laz::detail::ensureRegisteredNow(&::laz_reg_TFloatSpinEdit);
#endif
    }
#ifdef LAZCPP_USE_STATIC
    static constexpr LazStaticRegFn staticRegFn() noexcept { return &::laz_reg_TFloatSpinEdit; }
#endif
    static FloatSpinEdit create(LazHandle owner, LazHandle parent = nullptr, double initial = 0.0) {
        ensureStaticRegistered();
        FloatSpinEdit w(LAZ_INVOKE(laz_create_control, "TFloatSpinEdit", owner, parent));
        w.value(initial);
        return w;
    }
    FloatSpinEdit &range(double minV, double maxV) { setFloat("MinValue", minV); setFloat("MaxValue", maxV); return *this; }
    FloatSpinEdit &value(double v) { return setFloat("Value", v); }
    double value() const { return getFloat("Value"); }
    FloatSpinEdit &increment(double step) { return setFloat("Increment", step); }
    FloatSpinEdit &onChange(std::function<void()> fn) { return onEvent("OnChange", std::move(fn)); }
};

class DateTimePicker : public WinControlBase<DateTimePicker> {
public:
    using WinControlBase::WinControlBase;
    static void ensureStaticRegistered() noexcept {
#ifdef LAZCPP_USE_STATIC
        ::laz::detail::ensureRegisteredNow(&::laz_reg_TDateTimePicker);
#endif
    }
#ifdef LAZCPP_USE_STATIC
    static constexpr LazStaticRegFn staticRegFn() noexcept { return &::laz_reg_TDateTimePicker; }
#endif
    static DateTimePicker create(LazHandle owner, LazHandle parent = nullptr) {
        ensureStaticRegistered();
        return DateTimePicker(LAZ_INVOKE(laz_create_control, "TDateTimePicker", owner, parent));
    }
    DateTimePicker &kind(const std::string &k) { return setStr("Kind", k); }
    DateTimePicker &unixTime(int64_t t) { LAZ_INVOKE(laz_dtp_set_unix, h_, t); return *this; }
    int64_t unixTime() const { return LAZ_INVOKE(laz_dtp_get_unix, h_); }
    DateTimePicker &onChange(std::function<void()> fn) { return onEvent("OnChange", std::move(fn)); }
};

class CheckBox : public WinControlBase<CheckBox> {
public:
    using WinControlBase::WinControlBase;
    static CheckBox create(LazHandle owner, LazHandle parent = nullptr, const std::string &cap = "") {
        CheckBox w(LAZ_INVOKE(laz_create_control, "TCheckBox", owner, parent));
        if (!cap.empty()) w.caption(cap);
        return w;
    }
    CheckBox &checked(bool v) { return setBool("Checked", v); }
    bool checked() const { return getBool("Checked"); }
    CheckBox &onChange(std::function<void()> fn) { return onEvent("OnChange", std::move(fn)); }
};

class RadioGroup : public WinControlBase<RadioGroup> {
public:
    using WinControlBase::WinControlBase;
    static void ensureStaticRegistered() noexcept {
#ifdef LAZCPP_USE_STATIC
        ::laz::detail::ensureRegisteredNow(&::laz_reg_TRadioGroup);
#endif
    }
#ifdef LAZCPP_USE_STATIC
    static constexpr LazStaticRegFn staticRegFn() noexcept { return &::laz_reg_TRadioGroup; }
#endif
    static RadioGroup create(LazHandle owner, LazHandle parent = nullptr, const std::string &cap = "") {
        ensureStaticRegistered();
        RadioGroup w(LAZ_INVOKE(laz_create_control, "TRadioGroup", owner, parent));
        if (!cap.empty()) w.caption(cap);
        return w;
    }
    Strings items() const { return Strings(getObj("Items")); }
    RadioGroup &itemIndex(int32_t i) { return setInt("ItemIndex", i); }
    int32_t itemIndex() const { return static_cast<int32_t>(getInt("ItemIndex")); }
};

class ComboBox : public WinControlBase<ComboBox> {
public:
    using WinControlBase::WinControlBase;
    static ComboBox create(LazHandle owner, LazHandle parent = nullptr) {
        return ComboBox(LAZ_INVOKE(laz_create_control, "TComboBox", owner, parent));
    }
    Strings items() const { return Strings(getObj("Items")); }
    ComboBox &addItem(const std::string &s) { items().add(s); return *this; }
    ComboBox &style(const std::string &st) { return setStr("Style", st); }
    ComboBox &itemIndex(int32_t i) { return setInt("ItemIndex", i); }
    int32_t itemIndex() const { return static_cast<int32_t>(getInt("ItemIndex")); }
    ComboBox &text(const std::string &v) { return setStr("Text", v); }
    std::string text() const { return getStr("Text"); }
    ComboBox &onChange(std::function<void()> fn) { return onEvent("OnChange", std::move(fn)); }
};

class ListBox : public WinControlBase<ListBox> {
public:
    using WinControlBase::WinControlBase;
    static ListBox create(LazHandle owner, LazHandle parent = nullptr) {
        return ListBox(LAZ_INVOKE(laz_create_control, "TListBox", owner, parent));
    }
    Strings items() const { return Strings(getObj("Items")); }
    ListBox &addItem(const std::string &s) { items().add(s); return *this; }
    ListBox &itemIndex(int32_t i) { return setInt("ItemIndex", i); }
    int32_t itemIndex() const { return static_cast<int32_t>(getInt("ItemIndex")); }
};

class ProgressBar : public WinControlBase<ProgressBar> {
public:
    using WinControlBase::WinControlBase;
    static void ensureStaticRegistered() noexcept {
#ifdef LAZCPP_USE_STATIC
        ::laz::detail::ensureRegisteredNow(&::laz_reg_TProgressBar);
#endif
    }
#ifdef LAZCPP_USE_STATIC
    static constexpr LazStaticRegFn staticRegFn() noexcept { return &::laz_reg_TProgressBar; }
#endif
    static ProgressBar create(LazHandle owner, LazHandle parent = nullptr) {
        ensureStaticRegistered();
        return ProgressBar(LAZ_INVOKE(laz_create_control, "TProgressBar", owner, parent));
    }
    ProgressBar &range(int32_t minV, int32_t maxV) { setInt("Min", minV); setInt("Max", maxV); return *this; }
    ProgressBar &position(int32_t v) { return setInt("Position", v); }
    int32_t position() const { return static_cast<int32_t>(getInt("Position")); }
};

class TrackBar : public WinControlBase<TrackBar> {
public:
    using WinControlBase::WinControlBase;
    static void ensureStaticRegistered() noexcept {
#ifdef LAZCPP_USE_STATIC
        ::laz::detail::ensureRegisteredNow(&::laz_reg_TTrackBar);
#endif
    }
#ifdef LAZCPP_USE_STATIC
    static constexpr LazStaticRegFn staticRegFn() noexcept { return &::laz_reg_TTrackBar; }
#endif
    static TrackBar create(LazHandle owner, LazHandle parent = nullptr) {
        ensureStaticRegistered();
        return TrackBar(LAZ_INVOKE(laz_create_control, "TTrackBar", owner, parent));
    }
    TrackBar &range(int32_t minV, int32_t maxV) { setInt("Min", minV); setInt("Max", maxV); return *this; }
    TrackBar &position(int32_t v) { return setInt("Position", v); }
    int32_t position() const { return static_cast<int32_t>(getInt("Position")); }
    TrackBar &onChange(std::function<void()> fn) { return onEvent("OnChange", std::move(fn)); }
};

class Timer : public ComponentBase<Timer> {
public:
    using ComponentBase::ComponentBase;
    static Timer create(LazHandle owner, uint32_t intervalMs = 1000, bool start = false) {
        Timer t(LAZ_INVOKE(laz_create, "TTimer", owner));
        t.interval(intervalMs).enabled(start);
        return t;
    }
    Timer &interval(uint32_t ms) { return setInt("Interval", ms); }
    uint32_t interval() const { return static_cast<uint32_t>(getInt("Interval")); }
    Timer &enabled(bool v) { return setBool("Enabled", v); }
    bool enabled() const { return getBool("Enabled"); }
    Timer &onTimer(std::function<void()> fn) { return onEvent("OnTimer", std::move(fn)); }
};

class MenuItem : public ComponentBase<MenuItem> {
public:
    using ComponentBase::ComponentBase;
    MenuItem &caption(const std::string &v) { return setStr("Caption", v); }
    std::string caption() const { return getStr("Caption"); }
    MenuItem &shortCut(const std::string &s) { LAZ_INVOKE(laz_menu_set_shortcut, h_, s.c_str()); return *this; }
    MenuItem addSubItem(const std::string &cap, std::function<void()> fn = nullptr) {
        MenuItem mi(LAZ_INVOKE(laz_menu_add_item, h_, cap.c_str()));
        if (fn) mi.onClick(std::move(fn));
        return mi;
    }
    MenuItem &onClick(std::function<void()> fn) { return onEvent("OnClick", std::move(fn)); }
};

class MainMenu : public ComponentBase<MainMenu> {
public:
    using ComponentBase::ComponentBase;
    static MainMenu create(LazHandle owner) { return MainMenu(LAZ_INVOKE(laz_create, "TMainMenu", owner)); }
    MenuItem addTopMenu(const std::string &cap) { return MenuItem(LAZ_INVOKE(laz_menu_add_item, h_, cap.c_str())); }
};

class ToolButton : public ControlBase<ToolButton> {
public:
    using ControlBase::ControlBase;
    static void ensureStaticRegistered() noexcept {
#ifdef LAZCPP_USE_STATIC
        ::laz::detail::ensureRegisteredNow(&::laz_reg_TToolButton);
#endif
    }
#ifdef LAZCPP_USE_STATIC
    static constexpr LazStaticRegFn staticRegFn() noexcept { return &::laz_reg_TToolButton; }
#endif
};

class ToolBar : public WinControlBase<ToolBar> {
public:
    using WinControlBase::WinControlBase;
    static void ensureStaticRegistered() noexcept {
#ifdef LAZCPP_USE_STATIC
        ::laz::detail::ensureRegisteredNow(&::laz_reg_TToolBar);
#endif
    }
#ifdef LAZCPP_USE_STATIC
    static constexpr LazStaticRegFn staticRegFn() noexcept { return &::laz_reg_TToolBar; }
#endif
    static ToolBar create(LazHandle owner, LazHandle parent = nullptr) {
        ensureStaticRegistered();
        return ToolBar(LAZ_INVOKE(laz_create_control, "TToolBar", owner, parent));
    }
    ToolBar &showCaptions(bool v) { return setBool("ShowCaptions", v); }
    ToolBar &flat(bool v) { return setBool("Flat", v); }
    ToolBar &buttonSize(int32_t w, int32_t h) { setInt("ButtonWidth", w); setInt("ButtonHeight", h); return *this; }
    ToolButton addButton(const std::string &cap, std::function<void()> fn = nullptr) {
        ToolButton b(LAZ_INVOKE(laz_toolbar_add_button, h_, cap.c_str(), LAZ_TBS_BUTTON));
        if (fn) b.onClick(std::move(fn));
        return b;
    }
    ToolButton addSeparator() {
        return ToolButton(LAZ_INVOKE(laz_toolbar_add_button, h_, "", LAZ_TBS_SEPARATOR));
    }
};

class StatusBar : public WinControlBase<StatusBar> {
public:
    using WinControlBase::WinControlBase;
    static StatusBar create(LazHandle owner, LazHandle parent = nullptr) {
        return StatusBar(LAZ_INVOKE(laz_create_control, "TStatusBar", owner, parent));
    }
    StatusBar &simplePanel(bool v) { return setBool("SimplePanel", v); }
    StatusBar &simpleText(const std::string &v) { return setStr("SimpleText", v); }
    std::string simpleText() const { return getStr("SimpleText"); }
    LazHandle addPanel(const std::string &text, int32_t widthPx = 120) {
        return LAZ_INVOKE(laz_statusbar_add_panel, h_, text.c_str(), widthPx);
    }
    StatusBar &setPanelText(LazHandle panel, const std::string &text) {
        if (panel) LAZ_INVOKE(laz_prop_set_str, panel, "Text", text.c_str());
        return *this;
    }
    std::string panelText(LazHandle panel) const {
        return panel ? detail::copyStr(LAZ_INVOKE(laz_prop_get_str, panel, "Text")) : std::string();
    }
    StatusBar &setPanelWidth(LazHandle panel, int32_t widthPx) {
        if (panel) LAZ_INVOKE(laz_prop_set_int, panel, "Width", widthPx);
        return *this;
    }
};

class StringGrid : public WinControlBase<StringGrid> {
public:
    using WinControlBase::WinControlBase;
    static void ensureStaticRegistered() noexcept {
#ifdef LAZCPP_USE_STATIC
        ::laz::detail::ensureRegisteredNow(&::laz_reg_TStringGrid);
#endif
    }
#ifdef LAZCPP_USE_STATIC
    static constexpr LazStaticRegFn staticRegFn() noexcept { return &::laz_reg_TStringGrid; }
#endif
    static StringGrid create(LazHandle owner, LazHandle parent = nullptr, int32_t cols = 4, int32_t rows = 5) {
        ensureStaticRegistered();
        StringGrid g(LAZ_INVOKE(laz_create_control, "TStringGrid", owner, parent));
        g.colCount(cols).rowCount(rows);
        return g;
    }
    StringGrid &colCount(int32_t v) { return setInt("ColCount", v); }
    int32_t colCount() const { return static_cast<int32_t>(getInt("ColCount")); }
    StringGrid &rowCount(int32_t v) { return setInt("RowCount", v); }
    int32_t rowCount() const { return static_cast<int32_t>(getInt("RowCount")); }
    StringGrid &fixedCols(int32_t v) { return setInt("FixedCols", v); }
    StringGrid &fixedRows(int32_t v) { return setInt("FixedRows", v); }
    StringGrid &cell(int32_t c, int32_t r, const std::string &v) { LAZ_INVOKE(laz_grid_set_cell, h_, c, r, v.c_str()); return *this; }
    std::string cell(int32_t c, int32_t r) const { return detail::copyStr(LAZ_INVOKE(laz_grid_get_cell, h_, c, r)); }
    StringGrid &colWidth(int32_t c, int32_t px) { LAZ_INVOKE(laz_grid_set_col_width, h_, c, px); return *this; }
    StringGrid &rowHeight(int32_t r, int32_t px) { LAZ_INVOKE(laz_grid_set_row_height, h_, r, px); return *this; }
    StringGrid &clear() { LAZ_INVOKE(laz_grid_clear, h_); return *this; }
    StringGrid &onSelectCell(std::function<void(int32_t, int32_t, bool &)> fn) {
        if (!fn) { LAZ_INVOKE(laz_on_select_cell, h_, nullptr, nullptr, nullptr); return *this; }
        using Box = detail::CallbackBox<std::function<void(int32_t, int32_t, bool &)>>;
        struct Thunk {
            static void LAZ_CALL invoke(LazHandle, int32_t col, int32_t row, int32_t *canSel, void *ud) {
                auto *b = static_cast<Box *>(ud);
                typename Box::Guard guard(b);
                bool ok = (canSel && *canSel != 0);
                try { b->fn(col, row, ok); }
                catch (const std::exception &ex) { detail::RuntimeState::get().reportException(ex); }
                catch (...) { detail::RuntimeState::get().reportException(std::runtime_error("unknown C++ exception in onSelectCell callback")); }
                if (canSel) *canSel = ok ? 1 : 0;
            }
        };
        std::unique_ptr<Box> box(new Box(std::move(fn)));
        LAZ_INVOKE(laz_on_select_cell, h_, &Thunk::invoke, box.get(), &Box::destroy);
        box.release();
        return *this;
    }
    StringGrid &onDrawCell(std::function<void(Canvas, int32_t, int32_t, int32_t, int32_t, int32_t, int32_t, uint32_t)> fn) {
        if (!fn) { LAZ_INVOKE(laz_on_draw_cell, h_, nullptr, nullptr, nullptr); return *this; }
        using Box = detail::CallbackBox<std::function<void(Canvas, int32_t, int32_t, int32_t, int32_t, int32_t, int32_t, uint32_t)>>;
        struct Thunk {
            static void LAZ_CALL invoke(LazHandle, LazHandle cv, int32_t col, int32_t row,
                                        int32_t l, int32_t t, int32_t r, int32_t b, uint32_t st, void *ud) {
                auto *boxPtr = static_cast<Box *>(ud);
                typename Box::Guard guard(boxPtr);
                try { boxPtr->fn(Canvas(cv), col, row, l, t, r, b, st); }
                catch (const std::exception &ex) { detail::RuntimeState::get().reportException(ex); }
                catch (...) { detail::RuntimeState::get().reportException(std::runtime_error("unknown C++ exception in onDrawCell callback")); }
            }
        };
        std::unique_ptr<Box> box(new Box(std::move(fn)));
        LAZ_INVOKE(laz_on_draw_cell, h_, &Thunk::invoke, box.get(), &Box::destroy);
        box.release();
        return *this;
    }
};

class ValueListEditor : public WinControlBase<ValueListEditor> {
public:
    using WinControlBase::WinControlBase;
    static void ensureStaticRegistered() noexcept {
#ifdef LAZCPP_USE_STATIC
        ::laz::detail::ensureRegisteredNow(&::laz_reg_TValueListEditor);
#endif
    }
#ifdef LAZCPP_USE_STATIC
    static constexpr LazStaticRegFn staticRegFn() noexcept { return &::laz_reg_TValueListEditor; }
#endif
    static ValueListEditor create(LazHandle owner, LazHandle parent = nullptr) {
        ensureStaticRegistered();
        return ValueListEditor(LAZ_INVOKE(laz_create_control, "TValueListEditor", owner, parent));
    }
    ValueListEditor &setValue(const std::string &k, const std::string &v) {
        LAZ_INVOKE(laz_vle_set_value, h_, k.c_str(), v.c_str());
        return *this;
    }
    std::string value(const std::string &k) const {
        return detail::copyStr(LAZ_INVOKE(laz_vle_get_value, h_, k.c_str()));
    }
    ValueListEditor &colWidth(int32_t c, int32_t px) { LAZ_INVOKE(laz_grid_set_col_width, h_, c, px); return *this; }
};

class TreeNode {
public:
    explicit TreeNode(LazHandle h = nullptr) noexcept : h_(h) {}
    LazHandle raw() const noexcept { return h_; }
    explicit operator bool() const noexcept { return h_ != nullptr; }
    std::string text() const { return detail::copyStr(LAZ_INVOKE(laz_tree_node_get_text, h_)); }
    TreeNode &text(const std::string &v) { LAZ_INVOKE(laz_tree_node_set_text, h_, v.c_str()); return *this; }
    TreeNode &expand(bool rec = false) { LAZ_INVOKE(laz_tree_node_expand, h_, rec ? 1 : 0); return *this; }
    TreeNode &collapse(bool rec = false) { LAZ_INVOKE(laz_tree_node_collapse, h_, rec ? 1 : 0); return *this; }
    void remove() { if (h_) { LAZ_INVOKE(laz_tree_node_delete, h_); h_ = nullptr; } }

private:
    LazHandle h_;
};

class TreeView : public WinControlBase<TreeView> {
public:
    using WinControlBase::WinControlBase;
    static void ensureStaticRegistered() noexcept {
#ifdef LAZCPP_USE_STATIC
        ::laz::detail::ensureRegisteredNow(&::laz_reg_TTreeView);
#endif
    }
#ifdef LAZCPP_USE_STATIC
    static constexpr LazStaticRegFn staticRegFn() noexcept { return &::laz_reg_TTreeView; }
#endif
    static TreeView create(LazHandle owner, LazHandle parent = nullptr) {
        ensureStaticRegistered();
        return TreeView(LAZ_INVOKE(laz_create_control, "TTreeView", owner, parent));
    }
    TreeNode addRoot(const std::string &text) { return TreeNode(LAZ_INVOKE(laz_tree_add_root, h_, text.c_str())); }
    TreeNode addChild(const TreeNode &p, const std::string &text) {
        return TreeNode(LAZ_INVOKE(laz_tree_add_child, h_, p.raw(), text.c_str()));
    }
    int32_t count() const { return LAZ_INVOKE(laz_tree_count, h_); }
    TreeView &clear() { LAZ_INVOKE(laz_tree_clear, h_); return *this; }
    TreeNode selected() const { return TreeNode(LAZ_INVOKE(laz_tree_selected, h_)); }
    TreeView &fullExpand() { LAZ_INVOKE(laz_tree_full_expand, h_); return *this; }
    TreeView &fullCollapse() { LAZ_INVOKE(laz_tree_full_collapse, h_); return *this; }
    TreeView &onChange(std::function<void(LazHandle, TreeNode)> fn) {
        if (!fn) { LAZ_INVOKE(laz_on_tree_change, h_, nullptr, nullptr, nullptr); return *this; }
        using Box = detail::CallbackBox<std::function<void(LazHandle, TreeNode)>>;
        struct Thunk {
            static void LAZ_CALL invoke(LazHandle s, LazHandle n, void *ud) {
                auto *b = static_cast<Box *>(ud);
                typename Box::Guard guard(b);
                try { b->fn(s, TreeNode(n)); }
                catch (const std::exception &ex) { detail::RuntimeState::get().reportException(ex); }
                catch (...) { detail::RuntimeState::get().reportException(std::runtime_error("unknown C++ exception in TreeView::onChange callback")); }
            }
        };
        std::unique_ptr<Box> box(new Box(std::move(fn)));
        LAZ_INVOKE(laz_on_tree_change, h_, &Thunk::invoke, box.get(), &Box::destroy);
        box.release();
        return *this;
    }
};

class ListItem {
public:
    explicit ListItem(LazHandle h = nullptr) noexcept : h_(h) {}
    LazHandle raw() const noexcept { return h_; }
    explicit operator bool() const noexcept { return h_ != nullptr; }
    std::string caption() const { return detail::copyStr(LAZ_INVOKE(laz_lv_item_get_caption, h_)); }
    ListItem &caption(const std::string &v) { LAZ_INVOKE(laz_lv_item_set_caption, h_, v.c_str()); return *this; }
    ListItem &addSubItem(const std::string &v) { LAZ_INVOKE(laz_lv_item_add_sub, h_, v.c_str()); return *this; }
    std::string subItem(int32_t i) const { return detail::copyStr(LAZ_INVOKE(laz_lv_item_get_sub, h_, i)); }
    bool checked() const { return LAZ_INVOKE(laz_lv_item_get_checked, h_) != 0; }
    ListItem &checked(bool v) { LAZ_INVOKE(laz_lv_item_set_checked, h_, v ? 1 : 0); return *this; }

private:
    LazHandle h_;
};

class ListView : public WinControlBase<ListView> {
public:
    using WinControlBase::WinControlBase;
    static void ensureStaticRegistered() noexcept {
#ifdef LAZCPP_USE_STATIC
        ::laz::detail::ensureRegisteredNow(&::laz_reg_TListView);
#endif
    }
#ifdef LAZCPP_USE_STATIC
    static constexpr LazStaticRegFn staticRegFn() noexcept { return &::laz_reg_TListView; }
#endif
    static ListView create(LazHandle owner, LazHandle parent = nullptr) {
        ensureStaticRegistered();
        return ListView(LAZ_INVOKE(laz_create_control, "TListView", owner, parent));
    }
    ListView &viewStyle(const std::string &vs) { return setStr("ViewStyle", vs); }
    ListView &rowSelect(bool v) { return setBool("RowSelect", v); }
    ListView &gridLines(bool v) { return setBool("GridLines", v); }
    ListView &ownerData(bool v) { return setBool("OwnerData", v); }
    bool ownerData() const { return getBool("OwnerData"); }
    ListView &itemCount(int32_t n) {
        LazVal a[1] = {detail::makeArgInt(n)};
        this->callMethodVoid("SetItemCount", a, 1);
        return *this;
    }
    LazHandle addColumn(const std::string &cap, int32_t w = 120) { return LAZ_INVOKE(laz_lv_add_column, h_, cap.c_str(), w); }
    ListView &setColumnCaption(LazHandle col, const std::string &cap) {
        if (col) LAZ_INVOKE(laz_prop_set_str, col, "Caption", cap.c_str());
        return *this;
    }
    std::string columnCaption(LazHandle col) const {
        return col ? detail::copyStr(LAZ_INVOKE(laz_prop_get_str, col, "Caption")) : std::string();
    }
    ListView &setColumnWidth(LazHandle col, int32_t widthPx) {
        if (col) LAZ_INVOKE(laz_prop_set_int, col, "Width", widthPx);
        return *this;
    }
    ListItem addItem(const std::string &cap, const std::vector<std::string> &subs = {}) {
        ListItem it(LAZ_INVOKE(laz_lv_add_item, h_, cap.c_str()));
        for (const auto &s : subs) it.addSubItem(s);
        return it;
    }
    int32_t count() const { return LAZ_INVOKE(laz_lv_count, h_); }
    ListView &clear() { LAZ_INVOKE(laz_lv_clear, h_); return *this; }
    ListView &onSelectItem(std::function<void(ListItem, bool)> fn) {
        if (!fn) { LAZ_INVOKE(laz_on_list_select, h_, nullptr, nullptr, nullptr); return *this; }
        using Box = detail::CallbackBox<std::function<void(ListItem, bool)>>;
        struct Thunk {
            static void LAZ_CALL invoke(LazHandle, LazHandle item, int32_t sel, void *ud) {
                auto *b = static_cast<Box *>(ud);
                typename Box::Guard guard(b);
                try { b->fn(ListItem(item), sel != 0); }
                catch (const std::exception &ex) { detail::RuntimeState::get().reportException(ex); }
                catch (...) { detail::RuntimeState::get().reportException(std::runtime_error("unknown C++ exception in onSelectItem callback")); }
            }
        };
        std::unique_ptr<Box> box(new Box(std::move(fn)));
        LAZ_INVOKE(laz_on_list_select, h_, &Thunk::invoke, box.get(), &Box::destroy);
        box.release();
        return *this;
    }
    ListView &onData(std::function<void(ListItem, int32_t)> fn) {
        if (!fn) { LAZ_INVOKE(laz_on_list_data, h_, nullptr, nullptr, nullptr); return *this; }
        using Box = detail::CallbackBox<std::function<void(ListItem, int32_t)>>;
        struct Thunk {
            static void LAZ_CALL invoke(LazHandle, LazHandle item, int32_t idx, void *ud) {
                auto *b = static_cast<Box *>(ud);
                typename Box::Guard guard(b);
                try { b->fn(ListItem(item), idx); }
                catch (const std::exception &ex) { detail::RuntimeState::get().reportException(ex); }
                catch (...) { detail::RuntimeState::get().reportException(std::runtime_error("unknown C++ exception in onData callback")); }
            }
        };
        std::unique_ptr<Box> box(new Box(std::move(fn)));
        LAZ_INVOKE(laz_on_list_data, h_, &Thunk::invoke, box.get(), &Box::destroy);
        box.release();
        return *this;
    }
};

class Image : public ControlBase<Image> {
public:
    using ControlBase::ControlBase;
    static Image create(LazHandle owner, LazHandle parent = nullptr) {
        return Image(LAZ_INVOKE(laz_create_control, "TImage", owner, parent));
    }
    bool loadFromFile(const std::string &p) { return LAZ_INVOKE(laz_image_load_file, h_, p.c_str()) == LAZ_OK; }
    Image &stretch(bool v) { return setBool("Stretch", v); }
    Image &proportional(bool v) { return setBool("Proportional", v); }
};

class PaintBox : public ControlBase<PaintBox> {
public:
    using ControlBase::ControlBase;
    static PaintBox create(LazHandle owner, LazHandle parent = nullptr) {
        return PaintBox(LAZ_INVOKE(laz_create_control, "TPaintBox", owner, parent));
    }
    Canvas canvas() const { return Canvas(getObj("Canvas")); }
    PaintBox &onPaint(std::function<void()> fn) { return onEvent("OnPaint", std::move(fn)); }
};

template <typename Derived>
class FileDialogBase : public ComponentBase<Derived> {
public:
    using ComponentBase<Derived>::ComponentBase;
    Derived &title(const std::string &v) { return this->setStr("Title", v); }
    std::string title() const { return this->getStr("Title"); }
    Derived &filter(const std::string &v) { return this->setStr("Filter", v); }
    std::string filter() const { return this->getStr("Filter"); }
    Derived &defaultExt(const std::string &v) { return this->setStr("DefaultExt", v); }
    std::string defaultExt() const { return this->getStr("DefaultExt"); }
    Derived &initialDir(const std::string &v) { return this->setStr("InitialDir", v); }
    std::string initialDir() const { return this->getStr("InitialDir"); }
    Derived &fileName(const std::string &v) { return this->setStr("FileName", v); }
    std::string fileName() const { return this->getStr("FileName"); }
    LAZ_NODISCARD bool execute() { return LAZ_INVOKE(laz_dialog_execute, this->h_) != 0; }
};

class OpenDialog : public FileDialogBase<OpenDialog> {
public:
    using FileDialogBase::FileDialogBase;
    static void ensureStaticRegistered() noexcept {
#ifdef LAZCPP_USE_STATIC
        ::laz::detail::ensureRegisteredNow(&::laz_reg_TOpenDialog);
#endif
    }
#ifdef LAZCPP_USE_STATIC
    static constexpr LazStaticRegFn staticRegFn() noexcept { return &::laz_reg_TOpenDialog; }
#endif
    static OpenDialog create(LazHandle owner) {
        ensureStaticRegistered();
        return OpenDialog(LAZ_INVOKE(laz_create, "TOpenDialog", owner));
    }
    static Owned<OpenDialog> createStandalone() {
        ensureStaticRegistered();
        return Owned<OpenDialog>(LAZ_INVOKE(laz_create, "TOpenDialog", nullptr));
    }
};

class SaveDialog : public FileDialogBase<SaveDialog> {
public:
    using FileDialogBase::FileDialogBase;
    static void ensureStaticRegistered() noexcept {
#ifdef LAZCPP_USE_STATIC
        ::laz::detail::ensureRegisteredNow(&::laz_reg_TSaveDialog);
#endif
    }
#ifdef LAZCPP_USE_STATIC
    static constexpr LazStaticRegFn staticRegFn() noexcept { return &::laz_reg_TSaveDialog; }
#endif
    static SaveDialog create(LazHandle owner) {
        ensureStaticRegistered();
        return SaveDialog(LAZ_INVOKE(laz_create, "TSaveDialog", owner));
    }
    static Owned<SaveDialog> createStandalone() {
        ensureStaticRegistered();
        return Owned<SaveDialog>(LAZ_INVOKE(laz_create, "TSaveDialog", nullptr));
    }
};

// ============================================================================
// Lightweight Layout Helpers: HBox, VBox, FormLayout
// ============================================================================
class HBox {
public:
    HBox(int32_t x, int32_t y, int32_t height, int32_t gap = 8) noexcept
        : x_(x), y_(y), height_(height), gap_(gap) {}
    template <typename W>
    W &place(W &w, int32_t width) { w.bounds(x_, y_, width, height_); x_ += width + gap_; return w; }
    HBox &skip(int32_t px) noexcept { x_ += px; return *this; }
    int32_t x() const noexcept { return x_; }
    int32_t y() const noexcept { return y_; }

private:
    int32_t x_, y_, height_, gap_;
};

class VBox {
public:
    VBox(int32_t x, int32_t y, int32_t width, int32_t gap = 8) noexcept
        : x_(x), y_(y), width_(width), gap_(gap) {}
    template <typename W>
    W &place(W &w, int32_t height) { w.bounds(x_, y_, width_, height); y_ += height + gap_; return w; }
    HBox row(int32_t height, int32_t hGap = 8) noexcept { HBox hb(x_, y_, height, hGap); y_ += height + gap_; return hb; }
    VBox &skip(int32_t px) noexcept { y_ += px; return *this; }
    int32_t x() const noexcept { return x_; }
    int32_t y() const noexcept { return y_; }

private:
    int32_t x_, y_, width_, gap_;
};

class FormLayout {
public:
    FormLayout(LazHandle parent, int32_t x, int32_t y,
               int32_t labelW, int32_t fieldW,
               int32_t rowH = 26, int32_t rowGap = 10, int32_t colGap = 10) noexcept
        : parent_(parent), x_(x), y_(y), labelW_(labelW), fieldW_(fieldW),
          rowH_(rowH), rowGap_(rowGap), colGap_(colGap) {}

    template <typename ParentWidget>
    FormLayout(const ParentWidget &parent, int32_t x, int32_t y,
               int32_t labelW, int32_t fieldW,
               int32_t rowH = 26, int32_t rowGap = 10, int32_t colGap = 10) noexcept
        : FormLayout(parent.raw(), x, y, labelW, fieldW, rowH, rowGap, colGap) {}

    template <typename FieldWidget, typename... Args>
    FieldWidget addRow(const std::string &labelText, Args &&...args) {
        Label lbl = Label::create(parent_, parent_, labelText);
        lbl.autoSize(false).bounds(x_, y_ + 4, labelW_, rowH_ - 4);
        FieldWidget field = FieldWidget::create(parent_, parent_, std::forward<Args>(args)...);
        field.bounds(x_ + labelW_ + colGap_, y_, fieldW_, rowH_);
        y_ += rowH_ + rowGap_;
        return field;
    }

    FormLayout &skip(int32_t px) noexcept { y_ += px; return *this; }
    int32_t y() const noexcept { return y_; }
    int32_t totalWidth() const noexcept { return labelW_ + colGap_ + fieldW_; }

private:
    LazHandle parent_;
    int32_t x_, y_, labelW_, fieldW_, rowH_, rowGap_, colGap_;
};

} // namespace laz

#endif // LAZCPP_HPP
