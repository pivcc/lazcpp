**English** | [简体中文](../架构设计.md)

# lazcpp Architecture Specification (ABI v1)

This document is the authoritative architectural specification for `lazcpp`. All Pascal runtime units, C headers, C++17 SDK headers, build scripts, tests, and examples conform to this specification.

---

## 1. Design Goals & Core Principles

1. **Minimal, Direct Native Implementation**: Written from scratch directly on top of Lazarus 4.4 LCL and FPC 3.2.2 standard units — no legacy glue layers and no tens of thousands of duplicated per-class/per-property DLL exports.
2. **Orthogonal C ABI (140 Frozen Exports) + Automated Strongly-Typed C++17 Pipeline**:
   - All LCL `published` properties (including dotted sub-object paths such as `Font.Size`, `BorderSpacing.Around`, `ChildSizing.ControlsPerLine`, `EditLabel.Caption`) are accessed through a **universal FPC `TypInfo` RTTI engine**.
   - All `TNotifyEvent` events (`OnClick`, `OnChange`, `OnPaint`, `OnResize`, `OnTimer`, etc.) are bound by event name through a single generic entry point.
   - High-frequency non-published `public` methods (e.g. `TStringGrid.AutoSizeColumns`, `TEdit.SelectAll`, `TListView.SetItemCount`, `TLineSeries.AddXY`, `TSynEdit.GotoLine`) are declared in [spec/methods.json](../../spec/methods.json) and generated into modular Pascal dispatchers (`src/laz_methods_gen.pas`), invoked via a single **`laz_call_method(obj, method_name, args, argc, out_ret)`** entry point — **never inflating the C ABI export count**.
   - At build time, `laz_export_rtti_json()` reflects all registered classes from the compiled runtime, merges `spec/methods.json` + `3rd-party/*/lazcpp_plugin.json`, and generates the pure-header `include/lazcpp_widgets.hpp` (strongly-typed `laz::enums::*`, `FontProxy`/`BorderSpacingProxy`/`ChildSizingProxy`/`Strings` sub-object proxies, all RTTI properties/events, and declarative methods).
   - **Zero-ABI-Breakage Pruning**: Whether built with `-Preset minimal|standard|lcl-all|full`, `-Features ...`, or `-ScanDir <app_dir>` automatic tree-shaking, the dynamic/static library always keeps the exact **140 C ABI exports** frozen while FPC Smart Linking strips unused widget units.
3. **First-Class Pure-Text `.lfm` Support**: `lazcpp` embeds `LResources.LRSObjectTextToBinary` + `Classes.TReader` to load pure-text Lazarus `.lfm` files (with optional UTF-8 BOM) and binary `TPF0` streams directly from disk or memory, automatically ignoring Lazarus IDE design-time event stubs — enabling **human drag-and-drop in Lazarus IDE + AI direct `.lfm` editing + zero-layout C++ binding + zero-recompile visual inspection**.
4. **Cross-Platform C++17 First**:
   - Unified `LAZ_CALL` macro (`__stdcall` on Win32/Win64, `cdecl` on Linux/Unix/ARM64); UTF-8 strings everywhere;
   - Standard C `double` floats, 64-bit Unix timestamps (`int64_t`), fixed 16-byte `LazVal` tagged union;
   - Four seamless CMake consumption modes with **zero C++ source changes**: dynamic loading (`lazcpp::sdk`), import-lib / direct link (`lazcpp::sdk_import`), native true static link (`lazcpp::sdk_static`), and single-binary static embedded payload (`lazcpp::sdk_embedded`).

---

## 2. Layered Architecture Overview

```text
+-----------------------------------------------------------------------+
|  C++17 Application & AI Visual Inspection Layer                       |
|  - include/lazcpp.hpp          (Core SDK, RTTI, AliveToken, Proxies)  |
|  - include/lazcpp_widgets.hpp  (Auto-generated 104+ classes & enums)  |
|  - include/lazcpp_embedded.hpp (Zero-dep single-binary self-loader)   |
|  - include/lazcpp_inspect.hpp  (Overlap/overflow audit + PNG capture) |
|  - cmake/lazcppConfig.cmake  (sdk/sdk_import/sdk_static/sdk_embedded) |
+-----------------------------------------------------------------------+
                                  |  C ABI v1 (UTF-8, 140 frozen exports)
                                  v
+-----------------------------------------------------------------------+
|  lazcpp.dll / liblazcpp.so / liblazcpp.dylib (FPC 3.2.2 + LCL)        |
|  (Lazarus 4.4; Lazarus 5.0 RC1 for Linux GTK3)                        |
|  1. src/laz_types.pas          ABI info, 16B LazVal, TLS error/str    |
|  2. src/laz_rtti.pas           Universal TypInfo engine & dotted path |
|  3. src/laz_events.pas         Re-entrant-safe event slots + Destroy  |
|  4. src/laz_lfm.pas            Modular class registry + .lfm loader   |
|  5. src/laz_methods_gen.pas    Generated from spec/methods.json       |
|  6. src/laz_ops.pas            App, UI/async threads, Canvas, widgets |
+-----------------------------------------------------------------------+
```

---

## 3. Core Subsystems

### 3.1 ABI Negotiation, Error Model & String Lifetime (`laz_types.pas`)
- **ABI Probing**: `laz_abi_version()` returns `1`; `laz_get_abi_info()` returns `struct_size`, `abi_version`, `pointer_size`, `flags`, and `version_str`. `laz::Runtime` strictly validates ABI version, struct size, and pointer width at startup (preventing x86/x64 mismatches).
- **Thread-Local Error Slots**: Error codes `LAZ_OK (0)`, `LAZ_ERR_INVALID (1)`, `LAZ_ERR_NOT_FOUND (2)`, `LAZ_ERR_TYPE (3)`, `LAZ_ERR_EXCEPTION (4)` stored per-thread (`laz_last_error_code()` / `laz_last_error_message()` / `laz_clear_error()`). All Pascal exceptions are trapped at the C ABI boundary and never unwind into C++.
- **Zero-Free UTF-8 Return Strings**: Every `const char*` return passes through a per-thread 32-slot ring buffer `LazRetStr()`, safely copied into `std::string` by the C++ wrapper without cross-heap `free()`.

### 3.2 Universal RTTI Engine (`laz_rtti.pas`)
- **Dotted Sub-Object Path Resolution** (`ResolvePropPath(Root, "A.B.C", Target, PropInfo)`): Walks `tkClass` chains (e.g. `Font.Size`, `BorderSpacing.Around`, `ChildSizing.Layout`, `EditLabel.Caption`).
- **Unified Type Mapping**:
  - `laz_prop_get/set_int`: integers, booleans, enums, sets, chars, int64/uint64;
  - `laz_prop_get/set_float`: `double`;
  - `laz_prop_get/set_str`: UTF-8 strings + enum names (`"alClient"`, `"csDropDownList"`) + set literals (`"[fsBold]"`, `"[akLeft,akTop,akRight]"`);
  - `laz_prop_get/set_obj`: `tkClass` references (`Lines`, `Items`, `Canvas`, `Menu`);
  - `laz_prop_exists`: safe runtime property probing.

### 3.3 Re-Entrant-Safe Event Bridge & `AliveToken` (`laz_events.pas`)
- **Component-Owned Lifecycle**: Each event binding attaches a lightweight `TLazEventSlot(TComponent)` owned by the target component. On rebind, unbind (`nullptr`), or component/form destruction, `TLazEventSlot.Destroy` invokes the C++ destructor callback `dtor(userdata)` to release the heap `std::function`.
- **Re-Entrancy & Self-Destruction Hardening**:
  - Pascal side uses a zero-allocation stack-allocated dispatch frame linked list (`TDispatchFrame`) + `FInCall` / `FDetached` deferred cleanup so rebinding, unbinding, or synchronously destroying the owning form **inside its own callback** avoids UAF on `TLazEventSlot` (covered by stress tests).
  - C++ side wraps every typed thunk with atomic ref-counted `CallbackBox::Guard` and catches both `const std::exception&` and `(...)` so C++ exceptions do not cross the Pascal FFI boundary.
- **`laz_watch_destroy` & `laz::AliveToken`**: Attaches a lightweight destroy watcher to any `TComponent`; when the component is freed, its shared `std::atomic<bool>` flips to `false` synchronously, allowing `Runtime::postToUI(token, fn)` to skip queued tasks for closed windows instead of dereferencing destroyed handles.
- **Typed Event Bridges**: Generic `laz_on_notify` plus typed bridges for `OnClose`, `OnCloseQuery`, `OnKeyDown/Up`, `OnMouseDown/Up/Move`, `OnMouseWheel`, `OnSelectCell`, `OnDrawCell`, `OnTreeChange`, `OnSelectItem`, `OnData` (tested up to 500k virtual `TListView` rows), and `OnDropFiles`.

### 3.4 Modular Factory, Three-Tier Pruning & Native `.lfm` / `TPF0` Loader (`laz_lfm.pas`)
- **Feature Modules**: `core` (23 classes, always on), `ext` (47), `grids` (5), `datetime` (2), `dialogs` (12), `shell` (4), `lazctrls` (7), `storage` (3), plus optional heavy modules `printers` (3), `synedit` (8), `tachart` (5).
- **Three Pruning Tiers (140 exports always frozen)**:
  1. Presets: `minimal` (23), `standard` (89 built-in / 90 incl. `3rd-party`), `lcl-all` (103 built-in / 104 incl. `3rd-party`), `full` (119 built-in / 120 incl. `3rd-party`);
  2. Explicit feature list: `-Features core,grids,dialogs,shell` / `--features ...`;
  3. Automatic project tree-shaking: `-ScanDir <dir>` / `--scan-dir <dir>` scans `.lfm` and `.cpp` files and builds the minimal class closure.
- **Dual-Format Auto-Detection**: Detects 4-byte `TPF0` binary streams directly, or converts pure-text `.lfm` (with optional UTF-8 BOM) in memory via `LRSObjectTextToBinary`.
- **Strict Error Reporting with IDE Tolerance**: Benign IDE metadata (`OnPropertyNotFound`) and design-time event stubs (`OnFindMethod`) are safely skipped; an O(N) `LazValidateLfmText` preflight check rejects malformed list/object termination (e.g. `end` inside `(...)` or top-level `object end` that can trigger upstream `LRSObjectTextToBinary` infinite loops) with `LAZ_ERR_INVALID`; other malformed payloads (type mismatches, unknown child classes, truncated syntax) fail cleanly with `LAZ_ERR_EXCEPTION` and populate `laz_last_error_message()`.

### 3.5 Declarative Method Dispatch (`spec/methods.json` + `laz_call_method`)
- Non-published high-frequency `public` methods are declared in [spec/methods.json](../../spec/methods.json) (class name, feature guard, C++ name, argument/return types, and Pascal snippet).
- `scripts/gen-methods.ps1` generates `src/laz_methods_gen.pas` guarded by `{$IFDEF LAZ_FEAT_...}` so pruned builds strip unused dispatchers automatically, exposing all methods through a single `laz_call_method` entry point using 16-byte `LazVal` without adding C ABI symbols.
- `scripts/gen-widgets.ps1` merges `laz_export_rtti_json()` with `spec/methods.json` and `3rd-party/*/lazcpp_plugin.json` to generate `include/lazcpp_widgets.hpp`.

### 3.6 Threading & Cross-Thread UI Dispatch (`laz_ops.pas`)
- All widget operations must run on the UI thread (`laz_is_ui_thread()`).
- `laz_app_init()` records the UI thread ID and enables `Application.Scaled := True` for PerMonitorV2 HiDPI scaling.
- **Synchronous**: `laz::Runtime::runOnUI(fn)` (`Application.QueueAsyncCall` + `TEventObject` with `GAsyncLock: TCriticalSection` and bidirectional `std::atomic<int>` fences) returns values and rethrows C++ exceptions back to the caller thread.
- **Non-Blocking Asynchronous**: `laz::Runtime::postToUI(token, fn)` (`Application.QueueAsyncCall`, synchronized with `GAsyncLock: TCriticalSection`) dispatches safely from worker threads without deadlocking UI shutdown, and automatically skips execution if `token` has expired.

---

## 4. C++17 SDK, Single-Binary Static Mode & Visual Inspection

- **`include/lazcpp.hpp`**: Supports dynamic loading, import-lib (`LAZCPP_USE_IMPORT_LIB`), native true static link (`LAZCPP_USE_STATIC`), and static embedded (`LAZCPP_USE_EMBEDDED`). Child widgets created via `parent.add<W>()` are lightweight value handles owned by the LCL `Owner` tree; standalone top-level objects use RAII `laz::Owned<Form>` or `laz::StringList`. Provides native adaptive layouts (`align`/`anchors`/`margin`/`padding`/`gridLayout`/`Splitter`) plus lightweight `laz::FormLayout`, `VBox`, and `HBox`.
- **`include/lazcpp_embedded.hpp`**: Zero-dependency self-contained RFC 1951 DEFLATE inflater + 256-entry table CRC32 verifier. On Windows, unpacks atomically to `%LOCALAPPDATA%\lazcpp-cache\<tag>\` (where `<tag>` is a 16-hex SHA-256 prefix; compatible with `/MT` and `/MD`); on Linux, loads via `memfd_create` in memory (automatically preloading bundled `libQt5Pas.so.1` for Qt5 or `libQt6Pas.so.6` for Qt6) with fallback to `$XDG_CACHE_HOME/lazcpp/<tag>/`; on macOS, unpacks to `~/Library/Caches/lazcpp/<tag>/` (no `memfd_create`).
- **`include/lazcpp_inspect.hpp`**: `checkLayout(form)` detects sibling overlaps, parent overflow, and zero-size visible widgets; `listComponents(form)` dumps all named controls; `capturePng(form, path)` captures screenshots with zero external library dependencies on Windows (built-in PNG encoder), X11/Xvfb on Linux, and `screencapture` on macOS.

---

## 5. Repository Layout

```text
lazcpp/
├── README.md / README.zh-CN.md  # Bilingual overview & quick start
├── AGENTS.md                    # Coding Agent quick guide
├── VERSION                      # Central release version (currently 1.6.5)
├── LICENSE / COPYING.LGPL / THIRD_PARTY_NOTICES.md # Lazarus modified LGPL, LGPL v2 text & third-party notices
├── build.bat                    # Windows build entry point (scripts/build.ps1)
├── spec/
│   └── methods.json             # Declarative high-frequency public methods
├── 3rd-party/
│   └── laz_gauge/               # Bundled manifest plugin example (TLazLedGauge)
├── src/                         # Native Pascal runtime source
│   ├── lazcpp.lpr / .lpi / _full.lpi
│   ├── laz_types.pas
│   ├── laz_rtti.pas
│   ├── laz_events.pas
│   ├── laz_lfm.pas
│   ├── laz_methods_gen.pas
│   ├── laz_ops.pas
│   └── laz_static_rt.pas / laz_static_sysinit_win32.pas / laz_static_sysinit_win64.pas / laz_static_tls_win.c
├── include/                     # C ABI + C++17 SDK + embedded + visual audit headers
│   ├── lazcpp.h
│   ├── lazcpp.hpp
│   ├── lazcpp_widgets.hpp
│   ├── lazcpp/widgets/          # 9 split category headers + enums.hpp (10 files total)
│   ├── lazcpp_embedded.hpp
│   └── lazcpp_inspect.hpp
├── cmake/                       # CMake config package & HiDPI manifest
│   ├── lazcppConfig.cmake
│   ├── lazcpp_app.manifest
│   └── lazcpp_app.rc
├── scripts/                     # Win/Linux/macOS build, codegen, static/embedded, test & packaging scripts
│   ├── build.ps1 / build-linux.sh / build-macos.sh
│   ├── gen-methods.ps1 / gen-widgets.ps1 / gen-import-lib.ps1
│   ├── gen-static-exports.py / gen-static-lib.ps1 / gen-static-lib-linux.sh / gen-static-lib-macos.sh / convert_fpc_coff.py
│   ├── gen-embedded-lib.ps1 / gen-embedded-lib.sh
│   ├── run-tests.ps1 / test-linux.sh / test-macos.sh / lfm-inspect.ps1 / lfm-inspect.sh
│   └── package.ps1 / package-linux.sh / package-macos.sh
├── tests/                       # Functional & cross-platform stress suites
│   ├── test_lazcpp.cpp
│   └── test_stress.cpp
├── examples/
│   ├── single-exe/              # lazcpp::sdk_embedded single-binary demo
│   ├── workbench/               # Pure C++17 3-pane adaptive workbench + Win11 Dark Mode
│   └── scada-studio/            # 145-widget / 5-tab pure-text .lfm SCADA showcase
├── doc/                         # Chinese docs + doc/en/ English docs + doc/images/
└── .github/workflows/ci.yml     # Windows + Linux + macOS cross-platform CI (11 build/smoke jobs + release)
```
