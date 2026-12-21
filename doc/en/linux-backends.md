**English** | [简体中文](../Linux跨平台实测与后端指南.md)

# Linux Cross-Platform Benchmarks & Backend Guide (Qt6 / Qt5 / GTK2 / GTK3)

`lazcpp` builds `liblazcpp.so`, `liblazcpp_embedded.a`, and (with `--static`) `liblazcpp_static.a` for Linux `x86_64` and `ARM64` from the exact same codebase and frozen **140-export C ABI**. All four widgetset backends (**Qt6**, **Qt5**, **GTK3**, **GTK2**) have been compiled, stress-tested, and visually inspected on **Ubuntu 26.04.1 LTS (WSL2)**, **Alibaba Cloud Linux 4 (`glibc 2.38`, `GCC 12.3.0`, `Qt 5.15.11`)**, **Ubuntu 24.04 CI (`Lazarus 3.0`)**, and **Debian 13 (`Lazarus 4.0`, `GCC 14.2`)** with FPC 3.2.2.

---

## 1. Backend Comparison Overview

| Backend | `minimal` (23 classes) | `lcl-all` + `3rd-party` (104 classes) | `sdk_embedded` `.a` | Functional & Stress Suites | `ScadaStudio.lfm` (145 widgets / 5 Tabs) | Typical Use Case |
|---|---:|---:|---:|---|---|---|
| **Linux Qt6** | **4.31 MB** (`x64`) / **4.67 MB** (`ARM64`) | **6.90 MB** (`x64`) / **7.40 MB** (`ARM64`) | **2.54 MB** (`x64`, incl. `libQt6Pas.so.6`) | **PASS** (`dlopen`, link, `memfd`, `disk`, full stress suite) | **5/5 Tabs `issues=0`**, Qt6 Fusion & HiDPI rendering | Modern distros (Ubuntu 24.04+ / Fedora / Arch) |
| **Linux Qt5** | **4.13 MB** (`x64`) / **4.52 MB** (`ARM64`) | **6.78 MB** (`x64`) / **7.28 MB** (`ARM64`) | **2.44 MB** (`x64`, incl. `libQt5Pas.so.1`) | **PASS** (incl. `openEuler 24.03 LTS` smoke, full stress suite) | **5/5 Tabs `issues=0`**, `GLIBC_2.34` max imported symbol | Broad glibc / enterprise distro compatibility |
| **Linux GTK2** | **4.39 MB** | **6.78 MB** | **1.89 MB** | **PASS** (`dlopen`, link, `memfd`, `disk`, full stress suite) | **5/5 Tabs `issues=0`**, zero Qt deps & zero console warnings | No-Qt / legacy hosts |
| **Linux GTK3** *(Lazarus 5.0 RC1)* | **4.39 MB** (`x64`) / **4.82 MB** (`ARM64`) | **7.05 MB** (`x64`) / **7.60 MB** (`ARM64`) | **1.94 MB** (`x64` & `ARM64`, zero QtPas) | **PASS** (`dlopen`, link, `memfd`, `disk`, `openEuler` smoke, full stress suite) | **5/5 Tabs `issues=0`**, compact CSS + `GtkCssProvider` dark mode | Zero-QtPas modern GTK3 (Wayland & X11 via GDK) |
| *(Ref)* Windows Win64 | 3.09 MB | 4.74 MB | 1.57 MB | **PASS** (Win64 + Win32 + MinGW-w64, full stress suite) | **5/5 Tabs `issues=0`** | Windows baseline reference |

### Same-LFM Multi-Backend Rendering Comparison (Qt6 / Qt5 / GTK2)

All three screenshots render the **exact same pure-text `examples/scada-studio/forms/ScadaStudio.lfm`** (145 controls, 5 tabs, live 2-channel `Canvas` oscilloscope) captured automatically under headless Xvfb in GitHub Actions with `issues=0`:

| Linux Qt6 (`libQt6Pas` · Fusion) | Linux Qt5 (`libQt5Pas` · `GLIBC_2.34`) | Linux GTK2 (Zero Qt Dependencies) |
|---|---|---|
| ![Linux Qt6 SCADA](../images/linux-qt6-scada.png) | ![Linux Qt5 SCADA](../images/linux-qt5-scada.png) | ![Linux GTK2 SCADA](../images/linux-gtk2-scada.png) |

#### `lazcpp::sdk_embedded` Self-Contained Single-Binary Preview

| Linux Qt6 (`sdk_embedded`, `memfd_create`) | Linux Qt5 (`sdk_embedded`, `memfd_create`) |
|---|---|
| ![Linux Qt6 Single-Binary](../images/linux-qt6-single-exe.png) | ![Linux Qt5 Single-Binary](../images/linux-qt5-single-exe.png) |

### 1.1 Measured Stress, Concurrency & Resource-Leak Benchmarks (`tests/test_stress.cpp`)

> Historical snapshot captured before the stress suite was upgraded (`26/26` & `27/27` baseline; Lazarus 4.4 on Alibaba Cloud Linux 4). At that snapshot, `tests/test_stress.cpp` ran 8 threads / 2,000 `postToUI` calls / 300 cycles / 100 frames / 100k virtual `ListView` rows / 1 MB UTF-8 fuzz; the current suite runs **16 threads / 8,000 posts / 1,000 cycles / 200 frames (macOS: 25) / 500k rows / 2 MB UTF-8**.

| Platform & Backend | Stress Result | 300-Cycle Time | C++ Callback Leak | OS Handle Leak (FD / GDI / USER) | 300-Cycle RSS Delta | `320×240 blitRgba` + 500-pt `polyline` | 100k Virtual `ListView` (`itemCount`) |
|---|---|---|---|---|---|---|---|
| **Alibaba Linux 4 · Qt5** | **26/26 PASS** | 57.1 ms (`0.19 ms/form`) | `1 → 1` (**0**) | FD: `9 → 9` (**0**) | **+0.008 MB** | **379.8 FPS** (`2.63 ms`) | `0.006 ms` (`onDataHits=30`, true virtual) |
| **Alibaba Linux 4 · GTK2** | **26/26 PASS** | 79.0 ms (`0.26 ms/form`) | `1 → 1` (**0**) | FD: `9 → 9` (**0**) | **+0.004 MB** | **1095.8 FPS** (`0.91 ms`) | `0.004 ms` *(GTK2 TreeView probes rows eagerly)* |
| **Alibaba Linux 4 · GTK3** | **26/26 PASS** | 58.8 ms (`0.20 ms/form`) | `1 → 1` (**0**) | FD: `8 → 8` (**0**) | **0.000 MB** | **53.2 FPS** (`18.81 ms`) | `0.003 ms` |
| **Windows 11 · Win64** | **27/27 PASS** | 80.5 ms (`0.27 ms/form`) | `1 → 1` (**0**) | **GDI `11→11` (0) / USER `5→5` (0)** | **0.000 MB** | **590.7 FPS** (`1.69 ms`) | `0.004 ms` (`onDataHits=10`, true virtual) |
| **Windows 11 · Win32 (x86)** | **27/27 PASS** | 67.5 ms (`0.22 ms/form`) | `1 → 1` (**0**) | **GDI `11→11` (0) / USER `5→5` (0)** | **0.000 MB** | **462.5 FPS** (`2.16 ms`) | `0.003 ms` (`onDataHits=10`, true virtual) |

> **Production Takeaways**:
> - For broad `glibc` compatibility, prefer **`qt5`**: HiDPI support, true viewport virtualization for virtual `ListView` (`onDataHits=30`), and `lazcpp::sdk_embedded` automatically bundles `libQt5Pas.so.1` so target hosts do **not** need `libqt5pas` pre-installed.
> - **GTK2** suits minimal-dependency hosts, older distros, and high-throughput 2D X11 blitting (`1095 FPS` in the snapshot above). For 100k+ virtual `ListView` lists, prefer Qt5/Qt6.
> - **GTK3** *(Lazarus 5.0 RC1)* ships with zero LGPL v3 `libQt*Pas` dependency and native `GtkCssProvider` dark theme. On minimal Ubuntu / Debian hosts, install `libgtk-3-0 libharfbuzz-gobject0` (`libharfbuzz-gobject.so.0` is required at runtime).

---

## 2. Installing Dependencies & Building on Linux

### 2.1 Ubuntu / Debian
```bash
sudo apt update && sudo apt install -y \
  g++ cmake ninja-build python3 pkg-config \
  lazarus lazarus-src fpc lcl-gtk2 lcl-qt5 \
  libgtk2.0-dev libgtk-3-dev libqt5pas-dev \
  xvfb imagemagick scrot x11-utils fonts-wqy-zenhei
```

### 2.2 RHEL / Rocky / Alibaba Cloud Linux
If your distro repos do not ship Lazarus/FPC/`qt5pas`:
1. Install the official Lazarus 4.4 `x86_64` RPMs from SourceForge (`fpc-laz-3.2.2`, `fpc-src-laz-3.2.2`, `lazarus-project-4.4`);
2. Install `gtk2-devel gtk3-devel qt5-qtbase-devel qt5-qtx11extras-devel xorg-x11-server-Xvfb ImageMagick ninja-build cmake g++ python3`;
3. Build `libQt5Pas.so.1` matching your system Qt5 directly from Lazarus's bundled cbindings:
   ```bash
   cd /usr/share/lazarus/lcl/interfaces/qt5/cbindings
   qmake-qt5 Qt5Pas.pro && make -j"$(nproc)" && sudo make install && sudo ldconfig
   ```

### 2.3 Build, Test & Package Commands
```bash
# Build liblazcpp.so + liblazcpp_embedded.a (qt6 | qt5 | gtk2 | gtk3; add --static for liblazcpp_static.a)
bash scripts/build-linux.sh --ws qt5 --preset lcl-all

# Pruning presets & automatic tree-shaking
bash scripts/build-linux.sh --ws qt5 --preset minimal                  # 4.13 MB
bash scripts/build-linux.sh --ws qt5 --scan-dir examples/scada-studio  # 5.24 MB (34–35 classes)
bash scripts/build-linux.sh --ws qt5 --preset full                     # 9.80 MB (SynEdit + TAChart + Printers)

# Full test suite under Xvfb (dlopen + direct link + embedded memfd/disk + full stress suite + workbench + scada)
bash scripts/test-linux.sh qt6
bash scripts/test-linux.sh qt5
bash scripts/test-linux.sh gtk3
bash scripts/test-linux.sh gtk2

# Package release tarballs (build/artifacts/lazcpp-v<version>-linux-x64-<ws>.tar.gz + .sha256)
bash scripts/package-linux.sh qt6
bash scripts/package-linux.sh qt5
bash scripts/package-linux.sh gtk3
bash scripts/package-linux.sh gtk2
```

### 2.4 CMake Integration (Same `CMakeLists.txt` as Windows)
- `lazcpp::sdk` / `lazcpp::sdk_import`: auto-links `dl` + `pthread`, sets `$ORIGIN` RPATH, copies `liblazcpp.so`;
- **`lazcpp::sdk_static`** *(native true static link, built with `--static`)*: links `liblazcpp_static.a` directly with zero sidecar `liblazcpp.so` and zero runtime extraction;
- **`lazcpp::sdk_embedded`**: links `liblazcpp_embedded.a` (2.44 MB for Qt5 incl. `libQt5Pas.so.1`; 2.54 MB for Qt6 incl. `libQt6Pas.so.6`; 1.89 MB for GTK2), skips `.so` copy, producing a **~2.7 MB standalone single binary** loaded via `memfd_create` in pure memory (falling back to `$XDG_CACHE_HOME/lazcpp/<tag>/`; override with `LAZCPP_EMBED_MODE=disk` or `LAZCPP_EMBED_CACHE_DIR`).

---

## 3. Six Cross-Platform Issues Fixed in `lazcpp`

| # | Backend | Root Cause | Built-In Fix |
|---|---|---|---|
| 1 | **Qt5 / Qt6** | `TQtWidgetSet.Destroy` lazily constructed `QtDefaultContext` during teardown, segfaulting `libQt5Gui` | [src/laz_ops.pas](../../src/laz_ops.pas): pre-initialize `QtDefaultContext` / `QtScreenContext` in `laz_app_init` (`{$IF DEFINED(LCLQT5) OR DEFINED(LCLQT6)}`) |
| 2 | **Qt5 / Qt6** | ELF `.fini_array` destroyed `libQt5Core`/`libQt6Core` statics and `QThreadStorage` before `TQtWidgetSet.Destroy` ran, segfaulting in `QStatusBar::reformat()` or `QImage::paintEngine()` | [include/lazcpp.hpp](../../include/lazcpp.hpp) & [src/laz_rtti.pas](../../src/laz_rtti.pas): `dlopen(..., RTLD_NODELETE)` + `laz::Runtime` destructor frees `laz_app_main_form()` and invokes `__laz_teardown` (freeing `IDEIntf` layout globals before `Screen` in `full` builds) for both Qt5 and Qt6 before `main()` returns |
| 3 | **Qt5 / Qt6 `memfd`** | Closing `memfd` fd=3 after preloading `libQt5Pas.so.1` / `libQt6Pas.so.6` caused the next `memfd_create` to reuse `/proc/self/fd/3`, hitting glibc's cached DSO handle | [include/lazcpp_embedded.hpp](../../include/lazcpp_embedded.hpp): keep all `memfd` descriptors open until every `dlopen` completes, then close all |
| 4 | **GTK3** | Upstream Lazarus 4.4 `TGtk3SpinEdit.CreateWidget` casts `TCustomFloatSpinEdit` to `TCustomSpinEdit` (`Round(Increment) = 0` → GTK3 segfault) | [src/laz_rtti.pas](../../src/laz_rtti.pas) & [src/laz_lfm.pas](../../src/laz_lfm.pas): safely clamp `< 1.0` to `1.0` only under `{$IFDEF LCLGTK3}` and `{$IF lcl_major < 5}` |
| 5 | **GTK3 / WSLg** | `WAYLAND_DISPLAY` caused GTK3 to bypass `xvfb-run` and render black frames under headless Xvfb | [scripts/test-linux.sh](../../scripts/test-linux.sh) forces `env -u WAYLAND_DISPLAY GDK_BACKEND=x11 QT_QPA_PLATFORM=xcb`; [include/lazcpp_inspect.hpp](../../include/lazcpp_inspect.hpp) pumps frame clock before `capturePng` |
| 6 | **GTK2 / GTK3** | Default Linux sans-serif fonts are wider than Windows `Segoe UI`, and GTK3 Adwaita enforces `34 px` minimum edit height | Widened `Calibration Date` / `Signal Filter` in [ScadaStudio.lfm](../../examples/scada-studio/forms/ScadaStudio.lfm) and adjusted form row spacing in [test_lazcpp.cpp](../../tests/test_lazcpp.cpp) for uniform `issues=0` across all platforms |

---

## 4. GTK3 Version Notes & Cross-Platform `.lfm` Tips

- **Use Lazarus 5.0 RC1+ for GTK3**: Starting in `lazcpp v1.1.0`, Linux GTK3 (`x64` & `ARM64`) is built and CI-verified with **Lazarus 5.0 RC1** (`TMainMenu`, `TStatusBar`, `TFloatSpinEdit`, and `ScadaStudio` 5/5 tabs all pass with `issues=0`, plus built-in compact control CSS and `GtkCssProvider` dark mode). Older **Lazarus 4.4** GTK3 builds have upstream limitations (`TMainMenu` not rendered, `TStatusBar` panel text missing, `TFloatSpinEdit` workaround active).
- Prefer `Align` + `BorderSpacing` + `ChildSizing` over hardcoded pixel coordinates;
- Leave ~15–20% horizontal text margin on labels/combos to accommodate `Segoe UI` vs `DejaVu Sans` / CJK font metric differences;
- Under headless Xvfb without a window manager, set `Position = poDesigned` with explicit `Left`/`Top` (avoiding GTK2 `poScreenCenter` offset) and call `form.show()` before `laz::inspect::capturePng()`; note that Xvfb without a WM does not draw OS window title bars (though `form.caption()` and X11 `WM_NAME` still update normally from `.lfm`);
- Ship **`qt6`**, **`qt5`**, **`gtk3`** (Lazarus 5.0 RC1), or **`gtk2`** depending on target distro libraries and licensing preference.
