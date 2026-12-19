# AGENTS.md

Quick repository guide for AI / Coding Agents working with `lazcpp` (English & 中文 docs available):

- **Write C++17 GUI code or edit `.lfm` files**: read [doc/en/AI_GUIDE.md](doc/en/AI_GUIDE.md) ([中文](doc/AI_GUIDE.md)) first (4-line CMake, exact `laz::` APIs, RTTI dot-path properties, 5 `.lfm` layout rules, and zero-rebuild visual inspection loop).
- **Zero-rebuild `.lfm` layout audit & screenshots**: run `pwsh -NoProfile -File scripts\lfm-inspect.ps1 <file.lfm> build\lfm-inspect` (Windows) or `bash scripts/lfm-inspect.sh <file.lfm> build/lfm-inspect` (Linux/macOS), confirm `issues=0` across all tabs, and inspect the generated PNGs.
- **Modify `lazcpp` core runtime / C ABI / `3rd-party/` plugins / build scripts**: read [doc/en/architecture.md](doc/en/architecture.md) ([中文](doc/架构设计.md)), [doc/en/build-and-release.md](doc/en/build-and-release.md) ([中文](doc/构建与发布.md)), and [doc/en/third-party-controls.md](doc/en/third-party-controls.md) ([中文](doc/第三方控件接入.md)). Follow the orthogonal **frozen 140-export C ABI v1** principle (**additive-only** — never modify or remove existing exports; all LCL `published` properties go through `laz_rtti`, never add redundant per-class `Get/Set` exports; keep `lazcpp::sdk_static` working across Windows/Linux/macOS — pass `-Static` / `--static` when building static archives); after adding classes or `3rd-party/` plugins, run `.\build.bat -Arch all` (or `-Static`) to regenerate `include/lazcpp_widgets.hpp`.
- **Linux cross-platform builds & Qt6 / Qt5 / GTK2 / GTK3 testing**: read [doc/en/linux-backends.md](doc/en/linux-backends.md) ([中文](doc/Linux跨平台实测与后端指南.md)) and run `bash scripts/build-linux.sh --ws qt6|qt5|gtk2|gtk3 [--static]` and `bash scripts/test-linux.sh qt6|qt5|gtk2|gtk3`.
- **Common verification commands**:
  - `.\build.bat -Arch all -Static` (omit `-Static` to skip native static libraries)
  - `pwsh -NoProfile -File scripts\run-tests.ps1`
  - `pwsh -NoProfile -File scripts\lfm-inspect.ps1 examples\scada-studio\forms\ScadaStudio.lfm build\lfm-inspect`
  - `bash scripts/test-linux.sh qt6|qt5|gtk3|gtk2` (on Linux x64/ARM64 or WSL2, from repo root)
  - `bash scripts/test-macos.sh` (on macOS ARM64/x64, from repo root)
