**English** | [简体中文](../构建与发布.md)

# Build, Pruning, Testing & Release Guide

## 1. Prerequisites

- **Consuming the prebuilt SDK in C++**: Windows 10/11 + MSVC (VS 2019–2026) or **MinGW-w64 GCC**, Linux `g++`/`clang++` (`x86_64` or `ARM64`, incl. Debian/Ubuntu & RPM-based **openEuler 24.03 LTS**), or macOS Xcode `clang++` (`ARM64` Apple Silicon or `x86_64`) + CMake 3.15+. **No Lazarus or FPC installation required.**
- **Building the runtime from source**: Lazarus 4.4 + FPC 3.2.2 (on macOS Apple Silicon, install LLVM `lld` via `brew install lld` so `scripts/build-macos.sh` bypasses Apple Xcode 15/16 `ld_prime`'s FPC `-order_file` crash; on Linux, Lazarus 2.2 / 3.0 / 4.4 are supported, **GTK3** uses Lazarus 5.0 RC1, and Qt6 requires `libqt6pas-dev` or building `Qt6Pas.pro` from `lazarus-src`).

## 2. Windows Build & Pruning Tiers

```powershell
# Default: Win64 + Win32 lcl-all (104 classes: 103 built-in + 1 plugin), import libs, sdk_embedded & SDK
.\build.bat -Arch all

# Include native true static link libraries (lazcpp_static.lib, lazcpp_lcl.res, lazcpp_static_deps)
.\build.bat -Arch all -Static

# Pruning presets (all keep the exact 140 C ABI exports frozen!)
.\build.bat -Arch x64 -Preset minimal   # 23 core classes (3.09 MB DLL)
.\build.bat -Arch x64 -Preset standard  # 89 built-in classes (90 incl. 3rd-party)
.\build.bat -Arch all -Preset lcl-all   # 104 classes (103 built-in + 1 plugin, default)
.\build.bat -Arch all -Preset full      # 119 built-in / 120 incl. plugin (+ SynEdit, TAChart, Printers)

# Custom feature mix
.\build.bat -Arch x64 -Features core,grids,dialogs,shell

# Project-level automatic tree-shaking (.lfm + .cpp static scan)
.\build.bat -Arch x64 -ScanDir examples\scada-studio

# Optional: Authenticode-sign lazcpp.dll BEFORE compressing into lazcpp_embedded.lib
pwsh -NoProfile -File scripts\build.ps1 -Arch all -SignCommand 'signtool sign /fd SHA256 /tr http://timestamp.digicert.com /td SHA256 "{0}"'
```

> Helper tools:
> - Pass `-VerboseBuild` (`build.ps1`) or `--verbose` (`build-linux.sh` / `build-macos.sh`) to show full upstream FPC hints/notes (suppressed by default via `-vh- -vn-` for clean build/CI logs).
> - Run `pwsh -NoProfile -File scripts\scan-lcl-methods.ps1 -ClassName TStringGrid` to inspect candidate `public` methods from your local Lazarus source when adding entries to `spec/methods.json`.

### Measured Binary Sizes (Public GitHub Actions, 140 Frozen C ABI Exports)

| Preset / Target | Classes | Win64 / Win32 DLL | Win64 `sdk_embedded` `.lib` | Linux x64 / ARM64 Qt5 `.so` (`GLIBC_2.34`) | Linux x64 / ARM64 Qt6 `.so` | macOS ARM64 / x64 Cocoa `.dylib` |
|---|---:|---:|---:|---:|---:|---:|
| `minimal` | 23 | **3.09 MB** / — | **1.08 MB** | **4.13 MB** / **4.52 MB** | **4.31 MB** / **4.67 MB** | **3.71 MB** (`1.09 MB .a`) / **3.45 MB** (`1.17 MB .a`) |
| `ScanDir` (`scada-studio`) | 34–35 | **3.83 MB** / — | **1.32 MB** | **5.24 MB** / **5.69 MB** | **5.41 MB** / **5.84 MB** | **4.38 MB** (`1.29 MB .a`) / **4.11 MB** (`1.38 MB .a`) |
| `lcl-all` (default) | 104 | **4.74 MB** / **3.48 MB** | **1.57 MB** (`x86`: `1.32 MB`) | **6.78 MB** (`2.44 MB .a`) / **7.28 MB** (`2.39 MB .a`) | **6.90 MB** (`2.54 MB .a`) / **7.40 MB** (`2.47 MB .a`) | **5.16 MB** (`1.48 MB .a`) / **4.88 MB** (`1.59 MB .a`) |
| `full` (`SynEdit`/`TAChart`/`Printers`) | 119–120 | **7.11 MB** / — | — | **9.80 MB** / — | — | — |

### Generated SDK Layout (`build/sdk/`)
- `include/`: `lazcpp.h`, `lazcpp.hpp`, `lazcpp_embedded.hpp` (zero-dependency RFC 1951 DEFLATE + 256-entry table CRC32 loader), `lazcpp_widgets.hpp` (auto-generated 104 classes, 100 enums, 3,390 RTTI props/events, 52 expanded method bindings across 40 declarations + 9 split category headers and `enums.hpp` under `include/lazcpp/widgets/` = 10 files), `lazcpp_inspect.hpp`.
- `x64/` & `x86/` (Windows): `lazcpp.dll`, `lazcpp.lib`, `lazcpp.def`, `lazcpp_embedded.lib` (pure `.rdata` COFF archive — zero CRT binding, compatible with MSVC `/MT`/`/MD`/`/MTd`/`/MDd` and MinGW-w64 `-static`; x86 includes SafeSEH `@feat.00`); with `-Static`: `lazcpp_static.lib`, `lazcpp_lcl.res` (linked by MSVC/`clang-cl`), and `lazcpp_lcl_res.obj` (linked by MinGW-w64; `RT_VERSION` stripped to avoid conflicts with the host app's `VERSIONINFO`; single x64 `.lib` works across MSVC `/MT`/`/MTd`/`/MD`/`/MDd`, `clang-cl` + `lld-link`, and MinGW-w64; x86 static lib uses `/SAFESEH:NO`).
- `linux-x64/` & `linux-arm64/` (Linux): `liblazcpp.so`, `liblazcpp_embedded.a` (Qt5/Qt6 automatically embed `libQt5Pas.so.1` / `libQt6Pas.so.6`); with `--static`: `liblazcpp_static.a` & `lazcpp_static_deps.cmake`.
- `macos-arm64/` & `macos-x64/` (macOS): `liblazcpp.dylib` (`@rpath` install name, ad-hoc signed), `liblazcpp_embedded.a`; with `--static`: `liblazcpp_static.a` & `lazcpp_static_deps.cmake` (CMake auto-selects `-Wl,-ld_classic` when supported by the toolchain).
- `lazcppConfig.cmake`, `lazcpp_app.manifest` (MSVC), & `lazcpp_app.rc` (MinGW `windres` PerMonitorV2 HiDPI + ComCtl32 v6).
- *(Note: `build/rtti_catalog.json` lives at `build/` root and stores runtime-exported RTTI metadata for all registered classes.)*

## 3. Automated Testing, Stress Suite & Visual Inspection

```powershell
# Windows: runs dynamic + import-lib + zero-DLL sdk_embedded + 1,000-cycle / 16-thread / 500k-row stress suite (x64 & x86)
pwsh -NoProfile -File scripts\run-tests.ps1

# Zero-recompile .lfm audit & per-tab HiDPI PNG screenshots
pwsh -NoProfile -File scripts\lfm-inspect.ps1 examples\scada-studio\forms\ScadaStudio.lfm build\lfm-inspect
```

```bash
# Linux (x64 or ARM64): builds .so + .a, runs dlopen + link + embedded (memfd + disk) + full stress suite + workbench + scada under Xvfb
bash scripts/test-linux.sh qt6
bash scripts/test-linux.sh qt5
bash scripts/test-linux.sh gtk3
bash scripts/test-linux.sh gtk2

# macOS (ARM64 Apple Silicon or Intel x64): builds .dylib + .a, runs dlopen + link + embedded + full stress suite + workbench + single-exe + scada
bash scripts/test-macos.sh
```

## 4. Release Packaging & CI

Version is centrally controlled by the root [VERSION](../../VERSION) file (currently `1.5.7`, automatically overridden by the git tag on `v*` tag pushes).

```powershell
# Windows archive: build/artifacts/lazcpp-v<version>-win64-win32.zip + .sha256
pwsh -NoProfile -File scripts\package.ps1
```

```bash
# Linux archives: build/artifacts/lazcpp-v<version>-linux-<x64|arm64>-<ws>.tar.gz + .sha256
bash scripts/package-linux.sh qt6
bash scripts/package-linux.sh qt5
bash scripts/package-linux.sh gtk3
bash scripts/package-linux.sh gtk2

# macOS archive: build/artifacts/lazcpp-v<version>-macos-<arm64|x64>-cocoa.tar.gz + .sha256
bash scripts/package-macos.sh
```

GitHub Actions ([.github/workflows/ci.yml](../../.github/workflows/ci.yml)) automatically runs all **11 push/PR build/smoke CI jobs** (plus `publish-release` on tags and `windows-plugin-and-full-matrix` on schedule/manual dispatch = 13 job definitions total) — Windows (`x64` + `x86` MSVC & **MinGW-w64**), Linux `ubuntu:22.04` (`x64` + `arm64`, `qt5` + `gtk2` + `gtk3` on Lazarus 5.0 RC1, built on glibc 2.35 with max imported symbol **`GLIBC_2.34`**), Linux modern `qt6` (`x64` + `arm64`, built on `ubuntu-24.04`), **openEuler 24.03 LTS** out-of-the-box smoke (`x64` + `arm64`, zero Lazarus / zero `libQt5Pas`), and macOS (`arm64` Apple Silicon + `x64` Intel, native Cocoa) — including native **`lazcpp::sdk_static`** consumer smoke checks across all 3 desktop OSes. Pushing a version tag (`git tag v<version> && git push origin v<version>`) automatically publishes all 11 platform archives and `.sha256` checksums (22 release assets) to GitHub Releases once every job passes.
