**English** | [简体中文](../构建与发布.md)

# Build, Pruning, Testing & Release Guide

## 1. Prerequisites

- **Consuming the prebuilt SDK in C++**: Windows 10/11 + MSVC (VS 2019–2026) or Linux `g++`/`clang++` + CMake 3.15+. **No Lazarus or FPC installation required.**
- **Building the runtime from source**: Lazarus 4.4 + FPC 3.2.2 (plus Win32 cross-compiler on Windows if targeting x86; see [linux-backends.md](linux-backends.md) for Linux packages).

## 2. Windows Build & Three-Tier Pruning

```powershell
# Default: Win64 + Win32 lcl-all (104 classes incl. 3rd-party), import libs, sdk_embedded static libs & SDK
.\build.bat -Arch all

# Pruning presets (all keep the exact 140 C ABI exports frozen!)
.\build.bat -Arch x64 -Preset minimal   # 23 core classes (3.08 MB DLL)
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
> - Pass `-VerboseBuild` (`build.ps1`) or `--verbose` (`build-linux.sh`) to show full upstream FPC hints/notes (suppressed by default via `-vh- -vn-` for clean build/CI logs).
> - Run `pwsh -NoProfile -File scripts\scan-lcl-methods.ps1 -ClassName TStringGrid` to inspect candidate `public` methods from your local Lazarus source when adding entries to `spec/methods.json`.

### Measured Binary Sizes (140 Frozen C ABI Exports)

| Preset / Target | Classes | Win64 DLL | Win32 DLL | Win64 `sdk_embedded` `.lib` | Linux Qt5 `.so` | Linux Qt5 `sdk_embedded` `.a` |
|---|---:|---:|---:|---:|---:|---:|
| `minimal` | 23 | **3.08 MB** | — | — | **4.32 MB** | — |
| `ScanDir` (`scada-studio`) | 34–35 | **3.82 MB** | — | — | **5.42 MB** | — |
| `lcl-all` (default) | 104 | **4.74 MB** | **3.48 MB** | **1.57 MB** (`x86`: `1.32 MB`) | **6.92 MB** | **2.48 MB** (incl. `libQt5Pas.so.1`) |
| `full` (`SynEdit`/`TAChart`/`Printers`) | 119–120 | **7.11 MB** | — | — | **9.80 MB** | — |

### Generated SDK Layout (`build/sdk/`)
- `include/`: `lazcpp.h`, `lazcpp.hpp`, `lazcpp_embedded.hpp` (zero-dependency RFC 1951 DEFLATE + 256-entry table CRC32 loader), `lazcpp_widgets.hpp` (auto-generated 104 classes, 100 enums, 3,365 RTTI props/events, 52 methods), `lazcpp_inspect.hpp`.
- `x64/` & `x86/` (Windows): `lazcpp.dll`, `lazcpp.lib`, `lazcpp.def`, `lazcpp_embedded.lib` (pure `.rdata` COFF archive — zero CRT binding, compatible with `/MT`, `/MD`, `/MTd`, `/MDd`; x86 includes SafeSEH `@feat.00`).
- `linux-x64/` (Linux): `liblazcpp.so`, `liblazcpp_embedded.a`.
- `build/rtti_catalog.json`: runtime-exported RTTI metadata for all registered classes.
- `lazcppConfig.cmake` & `lazcpp_app.manifest` (PerMonitorV2 HiDPI + ComCtl32 v6).

## 3. Automated Testing, Stress Suite & Visual Inspection

```powershell
# Windows: runs dynamic + import-lib + zero-DLL sdk_embedded + 300-cycle GDI/USER/RSS stress suite (x64 & x86)
pwsh -NoProfile -File scripts\run-tests.ps1

# Zero-recompile .lfm audit & per-tab HiDPI PNG screenshots
pwsh -NoProfile -File scripts\lfm-inspect.ps1 examples\scada-studio\forms\ScadaStudio.lfm build\lfm-inspect
```

```bash
# Linux: builds .so + .a, runs dlopen + link + embedded (memfd + disk) + 26/26 stress + workbench + scada under Xvfb
bash scripts/test-linux.sh qt5
bash scripts/test-linux.sh gtk2
```

## 4. Release Packaging & CI

Version is centrally controlled by the root [VERSION](../../VERSION) file (`1.0.0`).

```powershell
# Windows archive: build/artifacts/lazcpp-v1.0.0-win64-win32.zip + .sha256
pwsh -NoProfile -File scripts\package.ps1
```

```bash
# Linux archives: build/artifacts/lazcpp-v1.0.0-linux-x64-<ws>.tar.gz + .sha256
bash scripts/package-linux.sh qt5
bash scripts/package-linux.sh gtk2
```

GitHub Actions ([.github/workflows/ci.yml](../../.github/workflows/ci.yml)) automatically runs both Windows (`x64` + `x86`, pruning, stress/leak suite, `workbench`, `single-exe` `/MT`, `scada-studio`, zip packaging) and Linux (`qt5` + `gtk2`, pruning, stress/leak suite, `single-exe`, `workbench`, `scada-studio`, tarball packaging) on every push and pull request.
