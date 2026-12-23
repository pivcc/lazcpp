**English** | [简体中文](README.zh-CN.md)

# lazcpp — Native C++11–C++23 & `.lfm` Desktop GUI Bridge for Lazarus LCL

[![CI](https://github.com/pivcc/lazcpp/actions/workflows/ci.yml/badge.svg)](https://github.com/pivcc/lazcpp/actions/workflows/ci.yml)
[![Conformance](https://img.shields.io/badge/conformance-lazcpp--lab-2ea44f)](https://github.com/pivcc/lazcpp-lab)
[![C++](https://img.shields.io/badge/C%2B%2B-11%20%7C%2014%20%7C%2017%20%7C%2020%20%7C%2023-00599C)](#quick-start-c-sdk)
[![ABI](https://img.shields.io/badge/C%20ABI%20v1-140%20frozen%20symbols-blue)](doc/en/architecture.md)
[![License](https://img.shields.io/badge/license-Lazarus%20modified%20LGPL-lightgrey)](LICENSE)

A lightweight, native **C++ + `.lfm` desktop GUI framework** built directly on **Lazarus LCL (`4.4` baseline; GTK3 on `5.0 RC1`) / FPC `3.2.2`** for **Windows (Win64/Win32, MSVC & MinGW-w64)**, **Linux (`x86_64` & `ARM64`, Qt6 / Qt5 / GTK3 / GTK2 + `openEuler 24.03 LTS`)**, and **macOS (Apple Silicon & Intel, native Cocoa)** — with **4 core CMake directives**, **no Lazarus/FPC required for C++ consumers**, and **140 frozen C ABI v1 symbols** backed by universal FPC RTTI. License: modified LGPL v2 with the Lazarus static-linking exception ([LICENSE](LICENSE), [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md)).

## Cross-Platform Screenshots (Same C++ / `.lfm` Code Across Windows, macOS & Linux)

### Pure-Text `.lfm` SCADA Studio (145 Widgets / 5 Tabs — Exact Same `.lfm`)

| Windows 11 (Win32) | macOS 15 (Native Cocoa) | Linux (Qt6) |
|---|---|---|
| ![Windows 11 SCADA Studio](doc/images/win11-scada.png) | ![macOS Cocoa SCADA Studio](doc/images/macos-cocoa-scada.png) | ![Linux Qt6 SCADA Studio](doc/images/linux-qt6-scada.png) |

### Cross-Platform Dark Mode (`Form::applyDarkTheme`)

| Windows 11 (Win32 Dark Mode — DWM + Subclassed) | macOS 15 (Apple Dark Aqua) | Linux Qt6 (Qt Palette + QSS) |
|---|---|---|
| ![Windows 11 Dark Workbench](doc/images/win11-workbench-dark.png) | ![macOS Cocoa Dark Workbench](doc/images/macos-cocoa-workbench-dark.png) | ![Linux Qt6 Dark Workbench](doc/images/linux-qt6-workbench-dark.png) |

> Linux **Qt5**, **GTK3** (`GtkCssProvider` dark CSS; native Wayland & X11 via GDK), and **GTK2** also ship with built-in dark mode. See side-by-side Linux multi-backend renders in [Linux Backends Guide](doc/en/linux-backends.md#same-lfm-multi-backend-rendering-comparison-qt6--qt5--gtk2).

## Quick Start (C++ SDK)

Supports **C++11 through C++23** (MSVC 2019–2026 `/MT` & `/MD`, MinGW-w64, GCC, Clang). No Lazarus or FPC installation is required when using a prebuilt SDK.

### 4-Line `lazcpp` CMake Integration

```cmake
cmake_minimum_required(VERSION 3.15)
project(myapp LANGUAGES CXX)
find_package(lazcpp CONFIG REQUIRED)              # -DCMAKE_PREFIX_PATH=<repo>/build/sdk
add_executable(myapp main.cpp)                    # add WIN32 + /ENTRY:mainCRTStartup (MSVC) or -mwindows (MinGW) to hide console
target_link_libraries(myapp PRIVATE lazcpp::sdk_import)
# Switch link mode with zero C++ code changes:
# - lazcpp::sdk_import   : import library / direct shared-lib link (default, smallest app binary)
# - lazcpp::sdk_static   : native static link (no sidecar lazcpp lib or runtime extraction; Linux Qt still dynamically links libQt*Pas)
# - lazcpp::sdk_embedded : self-contained single-file executable (embeds compressed runtime; pairs with MSVC /MT or MinGW -static)
# - lazcpp::sdk          : dynamic load lazcpp.dll / liblazcpp.so / liblazcpp.dylib (UTF-8 path safe)
lazcpp_configure_app(myapp)
# Optional helpers (zero breaking change when omitted):
# lazcpp_configure_app(myapp APP_ICON assets/app.ico) # Windows .ico (MSVC + MinGW)
# lazcpp_configure_app(myapp MACOS_BUNDLE BUNDLE_ID com.example.myapp APP_ICON assets/app.icns)
```

### Style 1: Pure C++ Code

```cpp
#include "lazcpp.hpp"

int main() {
    laz::Runtime runtime;
    auto app = laz::Application::instance();
    app.title("Hello lazcpp").initialize();

    auto form = app.createForm();
    form.caption("Hello lazcpp").clientSize(420, 180).center();

    auto edit = form.add<laz::Edit>("world").bounds(20, 20, 380, 26);
    auto btn  = form.add<laz::Button>("Greet").bounds(20, 64, 120, 30);
    btn.onClick([&]() {
        laz::Application::showMessage("Hello, " + edit.text() + "!");
    });

    app.run();
    return 0;
}
```

### Style 2: Pure-Text `.lfm` UI + Pure C++ Business Logic

```cpp
#include "lazcpp.hpp"
#include <cstdio>

int main() {
    laz::Runtime runtime;
    auto app = laz::Application::instance();
    app.initialize();

    // Loads pure-text .lfm natively (auto-ignores Lazarus IDE design-time event stubs)
    auto form = app.createForm();
    if (!form.loadFromFile("forms/ScadaStudio.lfm")) {
        std::fprintf(stderr, "LFM load error: %s\n", runtime.lastErrorMessage().c_str());
        return 1;
    }

    auto btnSend = form.find<laz::Button>("BtnConsoleSend");
    auto edCmd   = form.find<laz::Edit>("EdConsoleCmd");
    auto memoOut = form.find<laz::Memo>("ConsoleOutputMemo");

    btnSend.onClick([&]() {
        memoOut.append("scada> " + edCmd.text());
        edCmd.clear();
    });

    app.run();
    return 0;
}
```

## Key Highlights

- **140 Frozen C ABI v1 Symbols & Tree-Shaken Footprint**: Universal FPC `TypInfo` RTTI + declarative method dispatch avoids tens of thousands of per-property C exports. Four build tiers (`minimal`, `-ScanDir`, `lcl-all`, `full`) produce **3.09–7.11 MB** Windows DLLs, **4.13–9.80 MB** Linux `.so` (`x64`/`ARM64`; `qt5`/`gtk2`/`gtk3` built on `GLIBC_2.34` baseline, `qt6` built on Ubuntu 24.04), and **3.45–5.16 MB** macOS Cocoa `.dylib` (`arm64`/`x64`, `minimal`–`lcl-all`). See full size tables in [Build & Release](doc/en/build-and-release.md).
- **Strongly-Typed C++11–C++23 SDK + `3rd-party/` Manifest Plugins**: Hand-crafted core `include/lazcpp.hpp` + generated `include/lazcpp_widgets.hpp` (**104 classes: 103 built-in + 1 plugin, 100 `enum class` types, 3,390 RTTI properties/events, 52 expanded method bindings across 40 declarations excluding `full`**) and 9 split category headers + `enums.hpp` under `include/lazcpp/widgets/` for fast single-TU builds. Add a Pascal LCL component under `3rd-party/<name>/` with a `lazcpp_plugin.json` manifest (no hand-written C exports; see bundled `TLazLedGauge`). Optional `laz::Runtime::setErrorHandler(...)` / `LAZCPP_STRICT_RTTI` diagnostics are available for catching RTTI typos during development.
- **Human + AI Co-Authoring with Pure-Text `.lfm`**: Drag-and-drop layouts in Lazarus IDE or let AI edit the exact same pure-text `.lfm`, then run `scripts/lfm-inspect.ps1` (Windows) or `scripts/lfm-inspect.sh` (Linux/macOS) for zero-recompile overlap/overflow auditing and per-tab HiDPI PNG screenshots.
- **Hardened Lifecycle & Independent Conformance Suite ([`pivcc/lazcpp-lab`](https://github.com/pivcc/lazcpp-lab))**:
  - Re-entrant-safe event slots (no sustained leak within stress-gate bounds), `AliveToken` + `postToUI` cross-thread dispatch, C++ exception FFI firewall, and C-locale protection (`LC_NUMERIC=C`) across toolkits.
  - Verified on pushes to `main`/`master`/`v*` tags, PRs, and manual runs by **11 push/PR build/smoke CI jobs** (plus `publish-release` on tags and `windows-plugin-and-full-matrix` on schedule/manual dispatch — 13 job definitions total) plus the independent **[`pivcc/lazcpp-lab`](https://github.com/pivcc/lazcpp-lab)** black-box verification suite (140/140 C ABI coverage gate, 103-class RTTI sweep, chaos/fuzz, ASan/UBSan/TSan, HiDPI, Pure Wayland Weston, ABI v1 backward compatibility, and multi-round GDI/USER/FD/RSS soak tests). See benchmark details in [Linux Backends Guide](doc/en/linux-backends.md).

## Deployment Modes & Honest Scope

- **Choosing a Link Mode (`sdk_import` / `sdk_static` / `sdk_embedded` / `sdk`)**:
  - **`lazcpp::sdk_import`** *(default)*: Ships `lazcpp.dll` / `liblazcpp.so` / `liblazcpp.dylib` alongside your executable (with PE `VERSIONINFO` on Windows). Minimal build setup and straightforward dynamic LGPL relinking.
  - **`lazcpp::sdk_static`** *(native true static link — Windows Win64/Win32, Linux `x64`/`ARM64`, macOS `arm64`/`x64`)*: Links `lazcpp_static.lib` / `liblazcpp_static.a` directly into your executable with **zero sidecar `lazcpp` library and zero runtime temp extraction**. Optional widget groups (`ext`, `grids`, `datetime`, `dialogs`, `shell`, `lazctrls`, `storage`, `printers`, `synedit`, `tachart`, `3rd-party`) are registered lazily and dead-stripped when unused (`full` preset: Win64 MSVC `/MT` `8.26 MB → 4.72 MB` `-42.9%`, Linux Qt5 `strip` `9.43 MB → 3.80 MB` `-59.7%` for `button_only`; opt out via `lazcpp_enable_static_eager_all(<target>)`). On Windows, a single `x64` `.lib` works across MSVC (`/MT`, `/MTd`, `/MD`, `/MDd`), `clang-cl` + `lld-link`, and MinGW-w64 (`RT_VERSION` stripped to avoid conflicts with the host app's `VERSIONINFO`); on macOS it avoids temp `.dylib` loading, designed for Hardened Runtime `.app` signing (`-Wl,-ld_classic` auto-selected; `lazcpp` CI runs unsigned `static_smoke`, while Hardened Runtime signing is verified downstream in `lazcpp-lab`).
  - **`lazcpp::sdk_embedded`**: Bundles the compressed runtime (`~1.08–2.54 MB` `.lib`/`.a`) inside a single binary with CRC32-verified atomic extraction (Linux tries `memfd_create` first before disk cache). On restricted machines, override the cache directory via `LAZCPP_EMBED_CACHE_DIR` or switch to `lazcpp::sdk_static` / `lazcpp::sdk_import`.
  - **`lazcpp::sdk`**: Loads `lazcpp.dll` / `liblazcpp.so` / `liblazcpp.dylib` dynamically at runtime (no import library required; UTF-8/non-ASCII path safe), suited for plugin hosts, lazy loading, custom library paths, or fallback when the library is absent.
- **Image Header Precheck Boundary (`laz_image_load_file`)**: Validates file magic (ignoring spoofed extensions), size (128 MiB max), dimensions (16384 px / 64 MP max), and BMP DIB header / `biClrUsed` / `INT32_MIN` bounds via a single `TFileStream` for **BMP, PNG, and GIF**. Embedded `.lfm` images (`Picture.Data`/`Glyph.Data`/`Icon.Data`/`ImageList`) and other formats (JPEG/TIFF/ICO/PNM/XPM) are not dimension-prechecked here — avoid loading untrusted `.lfm` files.
- **Third-Party License Notices**: See [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md) for FPC, Lazarus LCL/optional packages, and LGPL v3 `libQt5Pas`/`libQt6Pas` obligations across `sdk_import`, `sdk_static` (Linux Qt still dynamically links `libQt*Pas`), and `sdk_embedded`.
- **ABI Evolution & Honest Scope**:
  - **Additive-only C ABI policy**: All 140 existing C ABI v1 signatures, packed struct layouts (`LazVal`, `LazAbiInfo`), and enum values are kept unchanged across v1.x releases so older binaries (e.g., `v1.1.0`) continue linking against newer shared libraries. New capabilities go through RTTI / `laz_call_method` first; future strongly-typed callbacks (if added) will only be appended without modifying existing symbols.
  - **Why LCL still needed cross-platform hardening in `lazcpp`**: LCL's track record comes from single-Pascal `.exe` apps on Win32/GTK2 with compile-time static `.lfm` files; wrapping it as a C++ library across 6 backends (incl. Qt6, GTK3/Wayland, Cocoa), foreign `std::thread`s, `processMessages()` polling, dynamic themes, and runtime `.lfm` loading surfaced boundary bugs that `lazcpp` & `lazcpp-lab` track as regression tests as they are found and fixed.
  - Focused on standalone lightweight native desktop tools (classic Win32 / Cocoa / Qt / GTK look and AI-editable `.lfm` workflows) rather than CSS/QML animation engines.
  - **Single-process, single-`Runtime` / single-main-event-loop model**: Inherited from LCL / Win32 / Cocoa / Qt / GTK; not designed to host multiple independent GUI runtimes or third-party DAW/host UI plugins inside one process.
  - For web dashboards or GPU viewports, embed WebView2 / DirectX / OpenGL on Windows via `Panel::hwnd()` (native `HWND` on Windows; toolkit widget handle `TQtWidget*`/`PGtkWidget*`/`NSView*` on Unix), draw custom graphics with `PaintBox` + `Canvas`, or add `BGRAControls` under `3rd-party/`.

## Documentation

| English | 简体中文 | Topic |
|---|---|---|
| [doc/en/architecture.md](doc/en/architecture.md) | [doc/架构设计.md](doc/架构设计.md) | **Core Spec**: 5-layer architecture, ABI v1, universal RTTI, re-entrant-safe events, `AliveToken`, `.lfm` loader |
| [doc/en/AI_GUIDE.md](doc/en/AI_GUIDE.md) | [doc/AI_GUIDE.md](doc/AI_GUIDE.md) | High-density C++ & `.lfm` cheat sheet for developers and AI coding agents |
| [doc/en/lfm-embedding.md](doc/en/lfm-embedding.md) | [doc/LFM内嵌与绑定.md](doc/LFM内嵌与绑定.md) | Build-time typed `.lfm` binding (`lfm2hpp.py`), `lazcpp_add_lfm`, embedding & wrapper hooks |
| [doc/en/evaluation-and-migration.md](doc/en/evaluation-and-migration.md) | [doc/选型与迁移.md](doc/选型与迁移.md) | Objective comparison vs Qt 6 / wxWidgets / ImGui / FLTK / WinUI 3, 104 `lcl-all` classes (119 built-in in `full`) & Qt migration guide |
| [doc/en/linux-backends.md](doc/en/linux-backends.md) | [doc/Linux跨平台实测与后端指南.md](doc/Linux跨平台实测与后端指南.md) | Linux Qt6 / Qt5 / GTK3 / GTK2 benchmarks, openEuler & Win11 stress results, and troubleshooting |
| [doc/en/third-party-controls.md](doc/en/third-party-controls.md) | [doc/第三方控件接入.md](doc/第三方控件接入.md) | `3rd-party/` manifest plugin spec, `TLazLedGauge` example, and open-source Lazarus widget integration |
| [doc/en/build-and-release.md](doc/en/build-and-release.md) | [doc/构建与发布.md](doc/构建与发布.md) | Win64/Win32, Linux (x64/ARM64) & macOS (ARM64/x64) builds, pruning tiers, `sdk_embedded`, signing & CI |
| [AGENTS.md](AGENTS.md) | — | Quick workspace guide for Coding Agents |
| [examples/single-exe/](examples/single-exe/README.md) | — | **`lazcpp::sdk_embedded` single-binary example** (Win64 MSVC `/MT` & MinGW `-static`, Linux `memfd`, macOS Cocoa) |
| [examples/workbench/](examples/workbench/README.md) | — | Pure C++ 3-pane adaptive workbench (cross-platform Dark Mode, Canvas plot & layout audit) |
| [examples/scada-studio/](examples/scada-studio/README.md) | — | 145-widget / 5-tab industrial SCADA UI loaded natively from pure-text `.lfm` |

## Build & Verify From Source

```powershell
# Windows: build Win64 + Win32 DLLs, MSVC import libs, sdk_embedded static libs & CMake SDK
.\build.bat -Arch all

# Run full Windows test + stress/leak suite (Win64 dyn/lib/embedded + Win32 lib/embedded)
pwsh -NoProfile -File scripts\run-tests.ps1

# Zero-recompile .lfm audit & per-tab HiDPI PNG capture (Windows / Linux & macOS)
pwsh -NoProfile -File scripts\lfm-inspect.ps1 examples\scada-studio\forms\ScadaStudio.lfm build\lfm-inspect
bash scripts/lfm-inspect.sh examples/scada-studio/forms/ScadaStudio.lfm build/lfm-inspect
```

```bash
# Linux (x64 or ARM64, Qt6 / Qt5 / GTK3 / GTK2): build .so + liblazcpp_embedded.a and run full test + stress + visual suite under Xvfb
bash scripts/test-linux.sh qt6
bash scripts/test-linux.sh qt5
LAZARUS_DIR=~/lazarus-5.0rc1 bash scripts/test-linux.sh gtk3
bash scripts/test-linux.sh gtk2

# macOS (Apple Silicon arm64 or Intel x64, Cocoa): build .dylib + liblazcpp_embedded.a and run full test + stress + layout suite
bash scripts/test-macos.sh
```

## License

`lazcpp` is licensed under the **GNU LGPL v2 with the Lazarus static-linking exception (modified LGPL)** — compatible with proprietary closed-source commercial applications. See [LICENSE](LICENSE) and [COPYING.LGPL](COPYING.LGPL).

> When redistributing prebuilt Linux Qt5 / Qt6 `sdk_embedded` binaries that embed `libQt5Pas.so.1` or `libQt6Pas.so.6`, note that `libQt5Pas` / `libQt6Pas` are built from Lazarus upstream (`lcl/interfaces/qt5|qt6/cbindings`) under the **GNU LGPL v3** (without a static-linking exception). Proprietary applications that wish to avoid LGPL v3 §4(d) relinking obligations should link dynamically (`lazcpp::sdk_import` / `lazcpp::sdk`) or ship the Linux **GTK3 / GTK2** backend instead.
