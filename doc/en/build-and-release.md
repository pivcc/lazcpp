**English** | [简体中文](../构建与发布.md)

# Build, Pruning, Testing & Release Guide

## 1. Prerequisites

- **Consuming the prebuilt SDK in C++**: Windows 10/11 + MSVC (VS 2019–2026) or **MinGW-w64 GCC**, Linux `g++`/`clang++` (`x86_64` or `ARM64`, incl. Debian/Ubuntu & RPM-based **openEuler 24.03 LTS**), or macOS Xcode `clang++` (`ARM64` Apple Silicon or `x86_64`) + CMake 3.15+. **No Lazarus or FPC installation required.**
- **Building the runtime from source**: Lazarus 4.4 + FPC 3.2.2 (on macOS Apple Silicon, install LLVM `lld` via `brew install lld` so `scripts/build-macos.sh` bypasses Apple Xcode 15/16 `ld_prime`'s FPC `-order_file` crash; on Linux, Lazarus 2.2 / 3.0 / 4.4 are supported, and Qt6 requires `libqt6pas-dev` or building `Qt6Pas.pro` from `lazarus-src`).

## 2. Windows Build & Three-Tier Pruning

```powershell
# Default: Win64 + Win32 lcl-all (104 classes incl. 3rd-party), import libs, sdk_embedded static libs & SDK
.\build.bat -Arch all

# Pruning presets (all keep the exact 140 C ABI exports frozen!)
.\build.bat -Arch x64 -Preset minimal   # 23 core classes (3.09 MB DLL)
.\build.bat -Arch x64 -Preset standard  # 68 classes
.\build.bat -Arch all -Preset lcl-all   # 104 classes (default)
.\build.bat -Arch all -Preset full      # 119 classes (+ SynEdit, TAChart, Printers)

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
- `include/`: `lazcpp.h`, `lazcpp.hpp`, `lazcpp_embedded.hpp` (zero-dependency RFC 1951 DEFLATE + 256-entry table CRC32 loader), `lazcpp_widgets.hpp` (auto-generated 104 classes, 100 enums, 3,365 RTTI props/events, 52 methods), `lazcpp_inspect.hpp`.
- `x64/` & `x86/` (Windows): `lazcpp.dll`, `lazcpp.lib`, `lazcpp.def`, `lazcpp_embedded.lib` (pure `.rdata` COFF archive — zero CRT binding, compatible with MSVC `/MT`/`/MD`/`/MTd`/`/MDd` and MinGW-w64 `-static`; x86 includes SafeSEH `@feat.00`).
- `linux-x64/` & `linux-arm64/` (Linux): `liblazcpp.so`, `liblazcpp_embedded.a` (Qt5/Qt6 automatically embed `libQt5Pas.so.1` / `libQt6Pas.so.6`).
- `macos-arm64/` & `macos-x64/` (macOS): `liblazcpp.dylib` (`@rpath` install name, ad-hoc signed), `liblazcpp_embedded.a`.
- `build/rtti_catalog.json`: runtime-exported RTTI metadata for all registered classes.
- `lazcppConfig.cmake`, `lazcpp_app.manifest` (MSVC), & `lazcpp_app.rc` (MinGW `windres` PerMonitorV2 HiDPI + ComCtl32 v6).

## 3. Automated Testing, Stress Suite & Visual Inspection

```powershell
# Windows: runs dynamic + import-lib + zero-DLL sdk_embedded + 1,000-cycle / 16-thread / 500k-row stress suite (x64 & x86)
pwsh -NoProfile -File scripts\run-tests.ps1

# Zero-recompile .lfm audit & per-tab HiDPI PNG screenshots
pwsh -NoProfile -File scripts\lfm-inspect.ps1 examples\scada-studio\forms\ScadaStudio.lfm build\lfm-inspect
```

```bash
# Linux (x64 or ARM64): builds .so + .a, runs dlopen + link + embedded (memfd + disk) + 26/26 stress + workbench + scada under Xvfb
bash scripts/test-linux.sh qt6
bash scripts/test-linux.sh qt5
bash scripts/test-linux.sh gtk2

# macOS (ARM64 Apple Silicon or Intel x64): builds .dylib + .a, runs dlopen + link + embedded + 26/26 stress + workbench + single-exe + scada
bash scripts/test-macos.sh
```

## 4. Release Packaging & CI

Version is centrally controlled by the root [VERSION](../../VERSION) file (`1.0.0`, automatically overridden by the git tag on `v*` tag pushes).

```powershell
# Windows archive: build/artifacts/lazcpp-v1.0.0-win64-win32.zip + .sha256
pwsh -NoProfile -File scripts\package.ps1
```

```bash
# Linux archives: build/artifacts/lazcpp-v1.0.0-linux-<x64|arm64>-<ws>.tar.gz + .sha256
bash scripts/package-linux.sh qt6
bash scripts/package-linux.sh qt5
bash scripts/package-linux.sh gtk2

# macOS archive: build/artifacts/lazcpp-v1.0.0-macos-<arm64|x64>-cocoa.tar.gz + .sha256
bash scripts/package-macos.sh
```

GitHub Actions ([.github/workflows/ci.yml](../../.github/workflows/ci.yml)) automatically runs all **9 CI jobs** on every push and pull request — Windows (`x64` + `x86` MSVC + **MinGW-w64**), Linux low-glibc `ubuntu:22.04` (`x64` + `arm64`, `qt5` + `gtk2`, `GLIBC_2.34`), Linux modern `qt6` (`x64` + `arm64`), **openEuler 24.03 LTS** out-of-the-box smoke (`x64` + `arm64`, zero Lazarus / zero `libQt5Pas`), and macOS (`arm64` Apple Silicon + `x64` Intel, native Cocoa). Pushing a version tag (`git tag v1.0.0 && git push origin v1.0.0`) automatically publishes all 9 platform archives and `.sha256` checksums to GitHub Releases once every job passes.
