# `3rd-party/` 第三方 Lazarus / Delphi 控件插件目录

将任意兼容 Lazarus（Win32/Win64、Linux `x64`/`ARM64` 或 macOS `arm64`/`x64`）的 Pascal 控件包放入本目录的子文件夹，并在该子文件夹根目录放置 `lazcpp_plugin.json`，运行 `.\build.bat -Arch all`（Linux：`bash scripts/build-linux.sh`；macOS：`bash scripts/build-macos.sh`）即可：

1. 自动编入运行库（`lazcpp.dll` / `liblazcpp.so` / `liblazcpp.dylib`，无需修改 `.lpi`）；
2. 自动注册进 `.lfm` 加载器与通用 RTTI 反射引擎；
3. 自动在 `include/lazcpp_widgets.hpp` 生成强类型 C++17 类、真 `enum class` 与声明式 `public` 方法。

详细规范请阅读 [doc/第三方控件接入.md](../doc/第三方控件接入.md)，完整示范插件见 [laz_gauge/](laz_gauge/README.md)。
