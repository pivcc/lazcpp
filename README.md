**English** | [简体中文](README.zh-CN.md)

# lazcpp — Modern C++17 & Native `.lfm` Desktop GUI Bridge for Lazarus LCL

A lightweight, native **C++17 + `.lfm` desktop GUI framework** built directly on top of **Lazarus LCL / FPC 3.2.2** (Lazarus 4.4 on Windows/macOS; distro Lazarus 2.2/3.0 or 4.4 for Linux Qt5/Qt6/GTK2; Lazarus 5.0 RC1 for GTK3), supporting **Windows (Win64 / Win32, MSVC & MinGW-w64)**, **Linux (`x86_64` & `ARM64`, Qt6 / Qt5 / GTK3 / GTK2 + `openEuler 24.03 LTS` verified)**, and **macOS (Apple Silicon `ARM64` & Intel `x86_64`, native Cocoa)** — with **4-line `lazcpp` CMake integration** (including optional `APP_ICON` and `MACOS_BUNDLE`), **self-contained single-file packaging (`lazcpp::sdk_embedded`)**, and an **AI-ready zero-recompile `.lfm` visual inspection loop**.

Instead of generating tens of thousands of duplicated C exports per widget property, `lazcpp` freezes the entire runtime behind **140 orthogonal C ABI v1 symbols** backed by a **universal FPC `TypInfo` RTTI reflection engine**, a **single-entry declarative method dispatcher**, **re-entrant-safe zero-leak event slots**, **thread-safe `AliveToken` async UI dispatch**, and **native pure-text `.lfm` loading**.

## Cross-Platform Screenshots (Same C++17 / `.lfm` Code Across Windows, macOS & Linux)

### Pure-Text `.lfm` SCADA Studio (145 Widgets / 5 Tabs — Exact Same `.lfm`)

| Windows 11 (Win32) | macOS 15 (Native Cocoa) | Linux (Qt6) |
|---|---|---|
| ![Windows 11 SCADA Studio](doc/images/win11-scada.png) | ![macOS Cocoa SCADA Studio](doc/images/macos-cocoa-scada.png) | ![Linux Qt6 SCADA Studio](doc/images/linux-qt6-scada.png) |

### Cross-Platform Dark Mode (`Form::applyDarkTheme`)

| Windows 11 (Win32 Dark Mode — DWM + Subclassed) | macOS 15 (Apple Dark Aqua) | Linux Qt6 (Qt Palette + QSS) |
|---|---|---|
| ![Windows 11 Dark Workbench](doc/images/win11-workbench-dark.png) | ![macOS Cocoa Dark Workbench](doc/images/macos-cocoa-workbench-dark.png) | ![Linux Qt6 Dark Workbench](doc/images/linux-qt6-workbench-dark.png) |

> Linux **Qt5**, **GTK3** (`GtkCssProvider` dark CSS; native Wayland & X11 via GDK, CI-verified under X11/Xvfb), and **GTK2** (reversible `.gtkrc` default-files overlay) also ship with built-in dark mode out of the box. See side-by-side Linux multi-backend rendering and the `sdk_embedded` single-binary preview in [Linux Backends Guide](doc/en/linux-backends.md#same-lfm-multi-backend-rendering-comparison-qt6--qt5--gtk2).

## Key Highlights

- **Tiny Footprint & Zero-ABI-Breakage Pruning**:
  - Frozen **140 C ABI exports** (`__stdcall` on Win, `cdecl` on Unix), compatible across MSVC 2019–2026 (`/MT` & `/MD`), Clang, MinGW, and GCC — **C++ consumers do not need Lazarus or FPC installed**.
  - Four build tiers (`minimal`, `-ScanDir` automatic tree-shaking, `lcl-all`, `full`):
    - **Windows Win64 DLL**: `3.09 MB` (`minimal`) / `3.83 MB` (`ScanDir` SCADA) / `4.74 MB` (`lcl-all`, 103 built-in + 1 bundled `3rd-party` = 104 classes) / `7.11 MB` (`full`, 119 built-in + 1 bundled `3rd-party` = 120 classes incl. `SynEdit` + `TAChart`); **Win32 x86**: `3.48 MB`.
    - **Linux Qt5 `.so` (built on Ubuntu 22.04, max ELF symbol `GLIBC_2.34`)**: `x86_64` `4.13 MB` (`minimal`) / `5.24 MB` (`ScanDir`) / `6.78 MB` (`lcl-all`, `2.44 MB .a`); **`ARM64`**: `4.52 MB` / `5.69 MB` / `7.28 MB` (`2.39 MB .a`).
    - **Linux Qt6 `.so` (Ubuntu 24.04 LTS baseline)**: `x86_64` `4.31 MB` (`minimal`) / `5.41 MB` (`ScanDir`) / `6.90 MB` (`lcl-all`, `2.54 MB .a`); **`ARM64`**: `4.67 MB` / `5.84 MB` / `7.40 MB` (`2.47 MB .a`).
    - **Linux GTK3 `.so` (built on Ubuntu 22.04, max ELF symbol `GLIBC_2.34`, Lazarus 5.0 RC1)**: `x86_64` `4.39 MB` (`minimal`) / `5.50 MB` (`ScanDir`) / `7.05 MB` (`lcl-all`, `1.94 MB .a`); **`ARM64`**: `4.82 MB` / `5.99 MB` / `7.60 MB` (`1.94 MB .a`).
    - **macOS Cocoa `.dylib`**: **Apple Silicon (`arm64`)** `3.71 MB` (`minimal`) / `4.38 MB` (`ScanDir`) / `5.16 MB` (`lcl-all`, `1.48 MB .a`); **Intel (`x86_64`)** `3.45 MB` / `4.11 MB` / `4.88 MB` (`1.59 MB .a`).
- **Self-Contained Single-File Executables (`lazcpp::sdk_embedded`)**:
  - Switch one CMake target (`lazcpp::sdk_import` → `lazcpp::sdk_embedded`) with **zero C++ code changes** to embed the compressed `lazcpp` runtime inside your executable (no external `lazcpp` shared library beside the binary; still links standard OS GUI libraries):
    - **Windows**: `lazcpp_embedded.lib` is pure read-only payload data (CRT-agnostic), pairing with MSVC `/MT` or MinGW-w64 `-static` (see [examples/single-exe](examples/single-exe/CMakeLists.txt)) for a ~**1.7–2.0 MB** (MSVC) self-contained `.exe` with zero `lazcpp.dll` or C/C++ runtime DLLs beside it, CRC32-verified atomic cache, and automatic PerMonitorV2 manifest.
    - **Linux (`x64` & `ARM64`, Qt6 / Qt5 / GTK3 / GTK2)**: ~**2.0–2.8 MB** self-contained binary (Qt5/Qt6 bundle `libQt5Pas.so.1` / `libQt6Pas.so.6`; GTK3 links system `libgtk-3` with zero Pascal-C++ binding dependency and supports Wayland & X11 via GDK, CI-verified under X11/Xvfb; loads in memory via `memfd_create` with disk-cache fallback; verified out-of-the-box on **openEuler 24.03 LTS** with zero Lazarus/FPC/`libQt5Pas`).
    - **macOS (`ARM64` & `x64`)**: embeds ad-hoc signed `liblazcpp.dylib` (`1.48–1.59 MB` `.a`), unpacked atomically to `~/Library/Caches/lazcpp/<tag>/` with zero external `.dylib` beside the binary.
- **Strongly-Typed Modern C++17 + `3rd-party/` Zero-Glue Plugins**:
  - Hand-crafted core SDK (`include/lazcpp.hpp`) + auto-generated strongly-typed `include/lazcpp_widgets.hpp` (**104 classes, 100 `enum class` types, 3,390 RTTI properties/events, 52 declarative methods**, and sub-object proxies).
  - Drop any third-party Pascal LCL component into `3rd-party/<name>/` with a compact `lazcpp_plugin.json` manifest (see bundled `TLazLedGauge`) to auto-expose it to `.lfm`, RTTI, and C++17.
- **Public GitHub Actions Stress & Zero-Leak Benchmarks** ([tests/test_stress.cpp](tests/test_stress.cpp)):
  - Hardened against mid-callback re-entrant self-rebind/self-unbind/self-destroying forms, cross-thread dangling handles (`AliveToken` + `postToUI`), and C++ exceptions crossing the FFI boundary.
  - Verified on every push across **11 public GitHub Actions jobs** (`windows-latest` MSVC + MinGW-w64, `ubuntu:22.04` Qt5/GTK2 x64 & ARM64, `ubuntu:22.04` Lazarus 5.0 RC1 GTK3 x64 & ARM64, `ubuntu-24.04`/`ubuntu-24.04-arm` Qt6 x64 & ARM64, `openeuler/openeuler:24.03-lts` x64 & ARM64 smoke, `macos-15` ARM64 & `macos-15-intel` Cocoa) — measured CI readings (`CallbackBox Δ=0` strictly asserted; OS handle/RSS leak gates enforced):
    - **1,000-cycle `.lfm`/widget/event soak**: **Win64/Win32 MSVC GDI Δ=0, USER Δ=0, RSS Δ=0 MB, CallbackBox Δ=0** (`110–154 ms`); **MinGW-w64 `-static` GDI/USER Δ=0, RSS Δ=+4 KB** (`112 ms`); **Linux Qt5/Qt6/GTK3/GTK2 & openEuler FD Δ=0, RSS Δ ≤ 8 KB, CallbackBox Δ=0** (GTK3 `x64` `157 ms`, `ARM64` `192–195 ms`, `openEuler` GTK3 `0 MB` delta); **macOS ARM64/x64 FD Δ=0, RSS Δ ≤ 0.05 MB, CallbackBox Δ=0**.
    - **16-thread 8,000× `postToUI(AliveToken, ...)`** with mid-flight form destruction: **`4000/4000` live hits, `0` hits after destroy, `0` wrong-thread** across all 11 CI targets.
    - **200-frame `320×240` `blitRgba` + 500-pt `polyline` software bridge** (25 vsync-paced frames on macOS; cloud runners / headless Xvfb software rendering): **< 1.0–1.5 ms/frame** on Windows & Linux Qt6/Qt5 (`Win64 MSVC ~0.94–1.01 ms`, `Linux Qt6 x64 ~1.14–1.42 ms`, `Linux GTK3 x64 ~1.42–1.52 ms`, `openEuler Qt5 x64 ~0.66 ms`).
    - **500,000-row virtual `ListView` (`OwnerData`) + 2 MB UTF-8 roundtrip**: `< 0.03 ms` setup across all 11 targets; true viewport virtualization on Windows (`onDataHits=11`), Linux Qt5 (`30`) / Qt6 (`39`) / openEuler Qt5 (`39`), and macOS Cocoa (`19`) *(GTK2/GTK3 `GtkTreeView` probes rows eagerly on initial layout)*.
- **Human + AI Co-Authoring with Pure-Text `.lfm` & Split Headers**:
  - Humans drag-and-drop layouts in Lazarus IDE; AI edits the exact same pure-text `.lfm` and runs `scripts/lfm-inspect.ps1` (Windows) or `scripts/lfm-inspect.sh` (Linux / macOS) for **zero-recompile** overlap/overflow auditing and per-tab PNG verification.
  - For faster single-TU compilation, include only the category headers you need under `include/lazcpp/widgets/` (`dialogs.hpp`, `grids.hpp`, `shell.hpp`, `datetime.hpp`, `lazctrls.hpp`, `storage.hpp`, `std_ext.hpp`; plus `synedit.hpp`/`tachart.hpp` when regenerated with `-Preset full`) instead of the full `include/lazcpp_widgets.hpp` umbrella header.
- **Honest Scope & Trade-Offs**:
  - Focuses on standalone lightweight desktop productivity/engineering tools (classic native Windows / Linux / macOS UIs and AI-editable pure-text `.lfm` layouts) rather than CSS/QML animations.
  - **Single-process, single-`Runtime` / single-main-event-loop model**: inherited from LCL / Win32 / Cocoa / Qt / GTK, so `lazcpp` is not intended for hosting multiple independent GUI runtimes or third-party DAW/host UI plugins inside one process.
  - When modern web dashboards or GPU viewports are needed, embed Edge WebView2 / DirectX / OpenGL on Windows via `Panel::hwnd()` (returns native `HWND` on Windows; toolkit widget handle `TQtWidget*`/`PGtkWidget*`/`NSView*` on Unix), draw custom graphics with `PaintBox` + `Canvas`, or drop `BGRAControls` into `3rd-party/`.

## Documentation

| English | 简体中文 | Topic |
|---|---|---|
| [doc/en/architecture.md](doc/en/architecture.md) | [doc/架构设计.md](doc/架构设计.md) | **Core Spec**: 5-layer architecture, ABI v1, universal RTTI, re-entrant zero-leak events, `AliveToken`, `.lfm` loader |
| [doc/en/AI_GUIDE.md](doc/en/AI_GUIDE.md) | [doc/AI_GUIDE.md](doc/AI_GUIDE.md) | High-density C++17 & `.lfm` cheat sheet for developers and AI coding agents |
| [doc/en/evaluation-and-migration.md](doc/en/evaluation-and-migration.md) | [doc/选型与迁移.md](doc/选型与迁移.md) | Objective comparison vs Qt 6 / wxWidgets / ImGui / FLTK / WinUI 3, all 119 built-in classes & Qt migration guide |
| [doc/en/linux-backends.md](doc/en/linux-backends.md) | [doc/Linux跨平台实测与后端指南.md](doc/Linux跨平台实测与后端指南.md) | Linux Qt6 / Qt5 / GTK3 / GTK2 benchmarks, openEuler & Win11 stress results, and troubleshooting |
| [doc/en/third-party-controls.md](doc/en/third-party-controls.md) | [doc/第三方控件接入.md](doc/第三方控件接入.md) | `3rd-party/` zero-glue plugin spec, `TLazLedGauge` example, and open-source Lazarus widget integration |
| [doc/en/build-and-release.md](doc/en/build-and-release.md) | [doc/构建与发布.md](doc/构建与发布.md) | Win64/Win32, Linux (x64/ARM64) & macOS (ARM64/x64) builds, build presets & pruning, `sdk_embedded`, signing & CI |
| [AGENTS.md](AGENTS.md) | — | Quick workspace guide for Coding Agents |
| [examples/single-exe/](examples/single-exe/README.md) | — | **`lazcpp::sdk_embedded` self-contained single-binary example** (Win64 MSVC `/MT` & MinGW `-static`, Linux `memfd`, macOS Cocoa + `AliveToken`) |
| [examples/workbench/](examples/workbench/README.md) | — | Pure C++17 3-pane adaptive workbench (cross-platform Dark Mode, Canvas plot & layout audit) |
| [examples/scada-studio/](examples/scada-studio/README.md) | — | 145-widget / 5-tab industrial SCADA UI loaded natively from pure-text `.lfm` |

## Quick Start (C++17 SDK)

### 4-Line `lazcpp` CMake Integration

```cmake
cmake_minimum_required(VERSION 3.15)
project(myapp LANGUAGES CXX)
find_package(lazcpp CONFIG REQUIRED)              # -DCMAKE_PREFIX_PATH=<repo>/build/sdk
add_executable(myapp main.cpp)                    # add WIN32 + /ENTRY:mainCRTStartup (MSVC) or -mwindows (MinGW) to hide console
target_link_libraries(myapp PRIVATE lazcpp::sdk_import)
# Pick any linking mode (zero C++ code changes):
# - lazcpp::sdk          : dynamic load lazcpp.dll / liblazcpp.so / liblazcpp.dylib
# - lazcpp::sdk_import   : import library / direct link (default)
# - lazcpp::sdk_embedded : self-contained single-file executable (embeds compressed lazcpp runtime;
#                          pairs with MSVC /MT or MinGW -static; Linux memfd_create + bundled libQt5Pas/libQt6Pas; macOS ad-hoc signed Cocoa)
lazcpp_configure_app(myapp)
# Optional helpers (zero breaking change when omitted):
# lazcpp_configure_app(myapp APP_ICON assets/app.ico) # Windows .ico (MSVC + MinGW)
# lazcpp_configure_app(myapp MACOS_BUNDLE BUNDLE_ID com.example.myapp APP_ICON assets/app.icns)
```

### Style 1: Pure C++17 Code (No Lazarus Required)

```cpp
#include "lazcpp.hpp"

int main() {
    laz::Runtime runtime; // Auto-resolves default library name in dynamic mode; pass an explicit path if needed
    auto app = laz::Application::instance();
    app.title("Hello lazcpp").initialize();

    auto form = app.createForm();
    form.caption("Hello lazcpp C++17").clientSize(420, 180).center();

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
