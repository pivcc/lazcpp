# single-exe 示例（`lazcpp::sdk_embedded` 单文件分发）

演示如何通过 **`lazcpp::sdk_embedded`** 将整个 GUI 运行时压缩静默内嵌进最终可执行文件，实现 **零外置 DLL / SO / dylib** 的单文件便携分发：

- **Windows（默认开启 `/MT` 静态 CRT）**：产出约 **~2.0 MB** 的纯单文件 `.exe`（同时无需 `lazcpp.dll` 与 `vcruntime140.dll`），首次运行自动原子解包至 `%LOCALAPPDATA%\lazcpp-cache\<hash>\` 并做 CRC32 校验，后续运行直接复用缓存；
- **Linux（Qt6 / Qt5 / GTK3 / GTK2）**：`Qt5`/`Qt6` 内置 `libQt5Pas.so.1` / `libQt6Pas.so.6` 后单文件可执行程序约 **~2.7 MB**（`GTK2`/`GTK3` 零 QtPas，`.a` 为 `1.89–1.94 MB`，体积更小），运行期优先使用 Linux `memfd_create` 纯内存零落盘加载，受限环境自动降级至 `$XDG_CACHE_HOME/lazcpp/<tag>/`；
- **macOS（`arm64` / `x64` Cocoa）**：同样支持 `lazcpp::sdk_embedded`（或免解压的 `lazcpp::sdk_static`）；
- 代码中同步示范了 **`AliveToken` + `postToUI`** 后台线程安全推送、**`PaintBox` 2D 折线绘制**、**亮/暗主题一键切换** 与 `--inspect <out.png>` 无头体检。

> 提示：自 `v1.4.0` 起，如目标环境禁止运行期临时目录解压（企业杀软管控或 macOS Hardened Runtime 公证），也可直接改用原生真静态链接 **`lazcpp::sdk_static`**（零外置动态库、零运行期解压，见根 [README.zh-CN.md](../../README.zh-CN.md)）。

## 构建与运行

### Windows（先在仓库根目录执行 `.\build.bat -Arch all`）

```powershell
cmake -S examples/single-exe -B build/single-exe -A x64
cmake --build build/single-exe --config Release

# 可将 Release\lazcpp_single_exe.exe 单独复制到任意空目录直接双击运行（同目录无 lazcpp.dll）
.\build\single-exe\Release\lazcpp_single_exe.exe

# 无头布局体检 + 暗黑模式截图
.\build\single-exe\Release\lazcpp_single_exe.exe --dark --inspect build\single-exe\preview.png
```

### Linux（先执行 `bash scripts/build-linux.sh --ws qt6|qt5|gtk3|gtk2`）

```bash
cmake -S examples/single-exe -B build/linux-single-exe -G Ninja -DCMAKE_BUILD_TYPE=Release
cmake --build build/linux-single-exe

# 直接运行单文件二进制（同目录无 liblazcpp.so，默认 memfd 纯内存加载）
./build/linux-single-exe/lazcpp_single_exe

# 可选：强制走磁盘缓存模式
LAZCPP_EMBED_MODE=disk ./build/linux-single-exe/lazcpp_single_exe
```

### macOS（先执行 `bash scripts/build-macos.sh`）

```bash
cmake -S examples/single-exe -B build/macos-single-exe -G Ninja -DCMAKE_BUILD_TYPE=Release
cmake --build build/macos-single-exe
./build/macos-single-exe/lazcpp_single_exe
```
