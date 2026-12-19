# lazcpp C++17 自适应三栏工作台样板（`workbench`）

演示 4 行 CMake 一键接入（`find_package(lazcpp CONFIG REQUIRED)`）、纯 C++17 自适应三栏布局、`FormLayout` 模态设置弹窗、`runOnUI` 跨线程调度、`--dark` 暗黑主题与 `--inspect` 布局体检/PNG 截图。

```powershell
# Windows
cmake -S examples/workbench -B build/workbench -A x64
cmake --build build/workbench --config Release
.\build\workbench\Release\lazcpp_workbench.exe --dark --inspect build/workbench/preview.png
```

```bash
# Linux / macOS
cmake -S examples/workbench -B build/unix-workbench -G Ninja -DCMAKE_BUILD_TYPE=Release
cmake --build build/unix-workbench
./build/unix-workbench/lazcpp_workbench --dark --inspect build/unix-workbench/preview.png
```
