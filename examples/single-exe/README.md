# single-exe 示例（`lazcpp::sdk_embedded` 单文件分发）

演示如何通过 **`lazcpp::sdk_embedded`** 将整个 GUI 运行时压缩静默内嵌进最终可执行文件，实现 **零外部 DLL / SO** 的单文件便携分发：

- **Windows（默认开启 `/MT` 静态 CRT）**：产出仅 **~2.0 MB** 的纯单文件 `.exe`（同时无需 `lazcpp.dll` 与 `vcruntime140.dll`），首次运行自动原子解包至 `%LOCALAPPDATA%\lazcpp-cache\<hash>\` 并做 CRC32 校验，后续秒级复用；
- **Linux（Qt5 / GTK2）**：产出仅 **~2.7 MB** 的单文件可执行程序（Qt5 自动一并内置 `libQt5Pas.so.1`），运行期优先使用 Linux `memfd_create` 纯内存零落盘加载，受限环境自动降级至 `$XDG_CACHE_HOME/lazcpp/<hash>/`；
- 代码中同步示范了 **`AliveToken` + `postToUI`** 后台线程安全推送、**`PaintBox` 2D 折线绘制**、**亮/暗主题一键切换** 与 `--inspect <out.png>` 无头体检。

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

### Linux（先执行 `bash scripts/build-linux.sh --ws qt5` 或 `--ws gtk2`）

```bash
cmake -S examples/single-exe -B build/linux-single-exe -G Ninja -DCMAKE_BUILD_TYPE=Release
cmake --build build/linux-single-exe

# 直接运行单文件二进制（同目录无 liblazcpp.so，默认 memfd 纯内存加载）
./build/linux-single-exe/lazcpp_single_exe

# 可选：强制走磁盘缓存模式
LAZCPP_EMBED_MODE=disk ./build/linux-single-exe/lazcpp_single_exe
```
