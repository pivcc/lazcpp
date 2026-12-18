# AGENTS.md

Quick repository guide for AI / Coding Agents working with `lazcpp` (English & 中文 docs available):

- **Write C++17 GUI code or edit `.lfm` files**: read [doc/en/AI_GUIDE.md](doc/en/AI_GUIDE.md) ([中文](doc/AI_GUIDE.md)) first (4-line CMake, exact `laz::` APIs, RTTI dot-path properties, 5 `.lfm` layout rules, and zero-rebuild visual inspection loop).
- **Zero-rebuild `.lfm` layout audit & screenshots**: run `pwsh -NoProfile -File scripts\lfm-inspect.ps1 <file.lfm> build\lfm-inspect`, confirm `issues=0` across all tabs, and inspect the generated PNGs.
- **Modify `lazcpp` core runtime / C ABI / `3rd-party/` plugins / build scripts**: read [doc/en/architecture.md](doc/en/architecture.md) ([中文](doc/架构设计.md)), [doc/en/build-and-release.md](doc/en/build-and-release.md) ([中文](doc/构建与发布.md)), and [doc/en/third-party-controls.md](doc/en/third-party-controls.md) ([中文](doc/第三方控件接入.md)). Follow the orthogonal minimal ABI principle: **all LCL `published` properties go through `laz_rtti`, never add redundant per-class `Get/Set` exports**; after adding classes or `3rd-party/` plugins, run `.\build.bat -Arch all` to regenerate `include/lazcpp_widgets.hpp`.
- **Linux cross-platform builds & Qt6 / Qt5 / GTK2 / GTK3 testing**: read [doc/en/linux-backends.md](doc/en/linux-backends.md) ([中文](doc/Linux跨平台实测与后端指南.md)) and run `bash scripts/build-linux.sh --ws qt6|qt5|gtk2|gtk3` and `bash scripts/test-linux.sh qt6|qt5|gtk2|gtk3`.
- **Common verification commands**:
  - `.\build.bat -Arch all`
  - `pwsh -NoProfile -File scripts\run-tests.ps1`
  - `pwsh -NoProfile -File scripts\lfm-inspect.ps1 examples\scada-studio\forms\ScadaStudio.lfm build\lfm-inspect`
  - `bash scripts/test-linux.sh qt6` / `qt5` (on Linux x64/ARM64 or WSL2, from repo root)
  - `bash scripts/test-macos.sh` (on macOS ARM64/x64, from repo root)
