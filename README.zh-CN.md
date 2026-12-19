[English](README.md) | **简体中文**

# lazcpp (Windows / Linux / macOS Modern C++17 & LFM Bridge for Lazarus LCL)

**从零设计的现代 C++17 + `.lfm` 原生桌面 GUI 库**（直接基于 Lazarus LCL / FPC 3.2.2；Windows / macOS 使用 Lazarus 4.4，Linux Qt5/Qt6/GTK2 使用发行版 Lazarus 2.2/3.0 或 4.4，GTK3 使用 Lazarus 5.0 RC1），原生支持 **Windows（Win64 / Win32，MSVC 与 MinGW-w64）**、**Linux（`x86_64` 与 `ARM64`，Qt6 / Qt5 / GTK3 / GTK2 + 欧拉 `openEuler 24.03 LTS` 实测通过）** 与 **macOS（Apple Silicon `ARM64` 与 Intel `x86_64`，原生 Cocoa）**。

`lazcpp` 摒弃了传统“为每个类的每个属性在 DLL 中生成上万个重复导出函数”的笨重思路，改用 **FPC `TypInfo` 通用 RTTI 反射引擎 + 单入口声明式方法分发 + 重入安全的类型化零泄漏事件桥 + `AliveToken` 跨线程安全投递 + 原生纯文本 `.lfm` 内存直载**，将整个动态库核心冻结在 **140 个正交 C ABI 符号**；支持 **四档无损 ABI 构建**（Windows `minimal` 3.09 MB / `-ScanDir` 3.83 MB / `lcl-all` 103 内置 + 1 扩展 = 104 类 4.74 MB / `full` 119 内置 + 1 扩展 = 120 类 7.11 MB；Linux Qt5/Qt6/GTK3 x64 4.13~7.05 MB / ARM64 4.52~7.60 MB；macOS Cocoa ARM64 3.71~5.16 MB / Intel 3.45~4.88 MB）；同时向上提供 **手写核心头 `lazcpp.hpp`** + **自动生成的全量强类型头 `lazcpp_widgets.hpp`（104 类、100 个 `enum class`、3,390 个 RTTI 属性/事件、52 个声明式 `public` 方法与子对象代理）**、**全平台自包含单文件内嵌运行时 `lazcpp::sdk_embedded`**（压缩后嵌入库 `.lib`/`.a` 体积：Win64 1.57 MB / Linux GTK3 1.94 MB、Qt5·Qt6 2.39~2.54 MB / macOS 1.48~1.59 MB）、4 行核心 CMake 接入（含可选 `APP_ICON` / `MACOS_BUNDLE`）与 AI 自动化视觉验收闭环。

## 跨平台真实渲染预览（同一份 C++17 / `.lfm` 代码，零改动跨 Windows / macOS / Linux）

### 纯文本 `.lfm` SCADA Studio（145 组件 / 5 页，同一份 `.lfm` 原生直载）

| Windows 11（Win32） | macOS 15（原生 Cocoa） | Linux（Qt6） |
|---|---|---|
| ![Windows 11 SCADA Studio](doc/images/win11-scada.png) | ![macOS Cocoa SCADA Studio](doc/images/macos-cocoa-scada.png) | ![Linux Qt6 SCADA Studio](doc/images/linux-qt6-scada.png) |

### 跨平台暗黑模式（`Form::applyDarkTheme`）

| Windows 11（Win32 暗黑主题：DWM + 子类化自绘） | macOS 15（原生 Dark Aqua） | Linux Qt6（Qt 调色板 + 样式表） |
|---|---|---|
| ![Windows 11 Dark Workbench](doc/images/win11-workbench-dark.png) | ![macOS Cocoa Dark Workbench](doc/images/macos-cocoa-workbench-dark.png) | ![Linux Qt6 Dark Workbench](doc/images/linux-qt6-workbench-dark.png) |

> Linux **Qt5**、**GTK3**（底层 GDK 原生支持 Wayland 与 X11，CI 在 X11/Xvfb 下验证，内置 `GtkCssProvider` 暗黑 CSS）与 **GTK2**（可逆 `.gtkrc` 默认文件叠层）同样开箱支持暗黑模式。更多 Linux 多后端同 `.lfm` 横向对比与 `sdk_embedded` 单文件渲染图见 [Linux 跨平台实测与后端指南](doc/Linux跨平台实测与后端指南.md#同-lfm-三后端横向渲染对比qt6--qt5--gtk2)。

## 文档导航（先看文档再动手）

| 中文文档 | English | 用途 |
|---|---|---|
| [doc/架构设计.md](doc/架构设计.md) | [architecture.md](doc/en/architecture.md) | **核心规范**：5 层架构、ABI v1、通用 RTTI 引擎、重入零泄漏事件、`AliveToken` 与 `.lfm` 直载 |
| [doc/AI_GUIDE.md](doc/AI_GUIDE.md) | [AI_GUIDE.md](doc/en/AI_GUIDE.md) | 给 AI / Coding Agent 与 C++ 开发者的高密度速查手册（4 行 CMake、精准 API、5 条 `.lfm` 规范、视觉自检） |
| [doc/选型与迁移.md](doc/选型与迁移.md) | [evaluation-and-migration.md](doc/en/evaluation-and-migration.md) | C++ 友好度客观评价、全部 119 个内置类与 3rd-party 清单、Qt/wxWidgets 逐项对标与迁移建议 |
| [doc/Linux跨平台实测与后端指南.md](doc/Linux跨平台实测与后端指南.md) | [linux-backends.md](doc/en/linux-backends.md) | **Linux 跨平台与多后端压测实测**：Qt6 / Qt5 / GTK3 / GTK2 对比、openEuler 与 Win11 压测报告与避坑清单 |
| [doc/第三方控件接入.md](doc/第三方控件接入.md) | [third-party-controls.md](doc/en/third-party-controls.md) | `3rd-party/` 零胶水插件接入规范、内置 `TLazLedGauge` 范例与 GitHub 开源控件集成 |
| [doc/构建与发布.md](doc/构建与发布.md) | [build-and-release.md](doc/en/build-and-release.md) | Win64/Win32、Linux（x64/ARM64）与 macOS（ARM64/x64）构建、档位裁剪、`sdk_embedded` 与 CI 发布 |
| [AGENTS.md](AGENTS.md) | — | 面向 Coding Agent 的仓库快速指引 |
| [examples/single-exe/](examples/single-exe/README.md) | — | **`lazcpp::sdk_embedded` 自包含单文件分发示例**（Win64 MSVC `/MT` & MinGW `-static`、Linux `memfd`、macOS Cocoa + `AliveToken`） |
| [examples/workbench/](examples/workbench/README.md) | — | 纯 C++17 三栏自适应工作台示例（含跨平台暗黑模式、Canvas 波形与巡检） |
| [examples/scada-studio/](examples/scada-studio/README.md) | — | 纯文本 `.lfm` + C++17 145 组件 / 5 标签页工业监控中心样板 |

## 对 C++ 用户的定位与客观评价

- **生产级底座 + 公开 GitHub Actions 11 目标压测证据**：底层直接链接 **已持续迭代 25 年以上的 Lazarus + Free Pascal（LCL）**；上层 C++ 封装已完成 **重入自改绑/自解绑/自毁防 UAF 加固**、`AliveToken` 防跨线程悬空句柄机制与全量异常 FFI 防火墙，并在 **11 个公开 GitHub Actions 任务**（`windows-latest` MSVC + MinGW-w64、`ubuntu:22.04`（最高 ELF 符号 `GLIBC_2.34`）Qt5/GTK2 x64 & ARM64、`ubuntu:22.04` Lazarus 5.0 RC1 GTK3 x64 & ARM64、`ubuntu-24.04`/`ubuntu-24.04-arm` Qt6 x64 & ARM64、`openeuler/openeuler:24.03-lts` x64 & ARM64 零 Lazarus 冒烟、`macos-15` ARM64 & `macos-15-intel` Cocoa）上通过扩容版 [tests/test_stress.cpp](tests/test_stress.cpp) 6 大项压测（`CallbackBox Δ=0` 严格断言，系统句柄与内存泄漏设门禁；以下为 CI 实测读数）：**1,000 轮循环实测 Win64/Win32 MSVC GDI/USER/RSS Δ=0（MinGW `-static` RSS Δ=+4 KB）、Linux Qt5/Qt6/GTK3/GTK2 与 openEuler FD Δ=0 & RSS Δ≤8 KB（GTK3 x64 157 ms / ARM64 192–195 ms / openEuler GTK3 Δ=0 MB）、macOS ARM64/x64 FD Δ=0 & RSS Δ≤0.05 MB、C++ CallbackBox 泄漏=0**；**16 线程 8,000 次 `postToUI` 并发销毁 `4000/4000` 命中且 `doomedAfter=0`**；**200 帧 `320×240` `blitRgba` + 500 点折线软件桥接耗时 `< 1.0–1.5 ms/帧`**（macOS 为 25 帧 vsync 节拍；云端无 GPU Xvfb 软渲染环境：Win64 MSVC `~0.94–1.01 ms` / Linux Qt6 `~1.14–1.42 ms` / Linux GTK3 `~1.42–1.52 ms` / openEuler Qt5 `~0.66 ms`）；**50 万行虚拟 `ListView` O(1) 切换 `<0.03 ms` + 2 MB UTF-8 精确往返**，在 Windows（`11`）、Linux Qt5/Qt6 与 openEuler（`30/39`）、macOS Cocoa（`19`）上均实现可视区真虚拟化（GTK2/GTK3 的 `GtkTreeView` 初始布局会主动探测行）。
- **为什么比传统 C 包装更轻量、更面向未来**：
  - 仅 **140 个正交 C 符号**，Win64 单 DLL 仅 **4.74 MB**（裁剪 `minimal` **3.09 MB**，Win32 **3.48 MB**；Linux Qt5/Qt6/GTK3/GTK2 `lcl-all` 约 **6.78~7.60 MB**，`minimal` **4.13~4.82 MB**；macOS Cocoa `.dylib` **3.45~5.16 MB**），FPC 增量编译仅需 **~1~4 秒**；
  - 任意 published 属性（含点号路径如 `"Font.Size"`、`"BorderSpacing.Around"`、`"ChildSizing.ControlsPerLine"`）均通过通用 RTTI 直接读写；需要全量强类型 IDE 补全时，包含自动生成的 `lazcpp_widgets.hpp` 即可使用 `laz::widgets::*` 全部 **104 个内置 + `3rd-party/` 扩展类（100 个强类型枚举、3,390 个强类型属性与事件、52 个声明式公开方法）**，且**底层导出永不膨胀**；
  - 纯 C++ 开发**无需安装 Lazarus/FPC**，4 行核心 CMake（`find_package(lazcpp CONFIG REQUIRED)`）自动配好 `/utf-8`、PerMonitorV2 高 DPI + ComCtl32 v6 清单、`lazcpp.lib` 与 `lazcpp.dll` 拷贝（或用 `lazcpp::sdk_embedded` 配合 MSVC `/MT` / MinGW `-static` 直接产出无外置 `lazcpp` 动态库的单文件可执行程序）。
- **对 AI 辅助开发高度友好**：
  - 提供精简速查手册 [doc/AI_GUIDE.md](doc/AI_GUIDE.md) 与黄金样板工程；
  - **纯文本 `.lfm` 人机共编**：人可在 Lazarus 可视化设计器拖拽布局，AI 可直接编辑同一份纯文本 `.lfm`（无需同步 `.pas`、无需预编译为二进制 `TPF0` 流、`lazcpp.dll` 原生直载，改完 `.lfm` **零重编 C++ 秒级生效**）；
  - 内置 `include/lazcpp_inspect.hpp` 与 `scripts/lfm-inspect.ps1`（Windows）/ `scripts/lfm-inspect.sh`（Linux / macOS），一条命令自动导出全部组件清单、逐标签页检查重叠/越界/零尺寸，并输出高 DPI PNG 截图供 AI 看图返工；同时提供按类别拆分的轻量头 `include/lazcpp/widgets/*.hpp`（`dialogs.hpp`、`grids.hpp`、`shell.hpp`、`lazctrls.hpp` 等）加速单文件编译。
- **客观边界**：
  - 聚焦独立轻量级 Windows / Linux / macOS 桌面工具与 AI 纯文本 `.lfm` 共编场景，偏经典原生生产力风格，不自带 CSS/QML 动效。
  - **单进程单 `Runtime` / 单主事件循环模型**：受限于 LCL / Win32 / Cocoa / Qt / GTK 底层单主循环架构，不适合在同一进程内挂载多套独立 GUI 运行时或作为第三方宿主 UI 插件。
  - 需要现代 Web/GPU 视图时，Windows 侧可通过 `Panel::hwnd()`（Windows 返回原生 `HWND`，Unix 返回后端控件句柄 `TQtWidget*`/`PGtkWidget*`/`NSView*`）嵌入 WebView2 / DirectX / OpenGL，或用 `PaintBox` + `Canvas` 自绘、在 `3rd-party/` 接入 `BGRAControls`；运行库链接 Lazarus LCL，遵循商业闭源友好的 **Lazarus modified LGPL** 协议。

## 快速上手（C++17 SDK）

### 4 行核心 CMake 接入

```cmake
cmake_minimum_required(VERSION 3.15)
project(myapp LANGUAGES CXX)
find_package(lazcpp CONFIG REQUIRED)              # -DCMAKE_PREFIX_PATH=<repo>/build/sdk
add_executable(myapp main.cpp)                    # Windows 隐藏控制台可加 WIN32 并配 /ENTRY:mainCRTStartup (MSVC) 或 -mwindows (MinGW)
target_link_libraries(myapp PRIVATE lazcpp::sdk_import)
# 三种接入模式任选其一（C++ 业务代码零改动）：
# - lazcpp::sdk          : 动态加载 lazcpp.dll / liblazcpp.so / liblazcpp.dylib
# - lazcpp::sdk_import   : 导入库/直接链接（默认）
# - lazcpp::sdk_embedded : 自包含单文件分发（将压缩的 lazcpp 运行时内嵌进可执行文件，无需旁置动态库；
#                          可搭配 MSVC /MT 或 MinGW -static，Linux 优先 memfd_create + 内置 libQt5Pas/libQt6Pas，macOS 内置已签名 Cocoa .dylib）
lazcpp_configure_app(myapp)
# 可选应用打包助手（省略时 100% 兼容旧用法）：
# lazcpp_configure_app(myapp APP_ICON assets/app.ico) # Windows 图标（MSVC 与 MinGW 均支持）
# lazcpp_configure_app(myapp MACOS_BUNDLE BUNDLE_ID com.example.myapp APP_ICON assets/app.icns)
```

### 方式一：纯 C++17 代码构建（无需安装 Lazarus）

```cpp
#include "lazcpp.hpp"

int main() {
    laz::Runtime runtime; // 动态模式默认自动查找 lazcpp.dll/liblazcpp.so/liblazcpp.dylib，亦可手动传入路径
    auto app = laz::Application::instance();
    app.title("Hello lazcpp").initialize();

    auto form = app.createForm();
    form.caption("Hello lazcpp C++17").clientSize(420, 180).center();

    auto edit = form.add<laz::Edit>("world").bounds(20, 20, 380, 26);
    auto btn  = form.add<laz::Button>("Greet").bounds(20, 64, 120, 30);
    btn.onClick([&]() {
        laz::Application::showMessage("Hello, " + edit.text() + "!");
    });

    app.run();
    return 0;
}
```

### 方式二：纯文本 `.lfm` 界面 + C++ 专注业务逻辑（推荐用于复杂界面）

```cpp
#include "lazcpp.hpp"
#include <cstdio>

int main() {
    laz::Runtime runtime;
    auto app = laz::Application::instance();
    app.initialize();

    // 直接加载纯文本 .lfm（零转换、自动忽略 Lazarus IDE 设计期事件占位符，亦兼容二进制 TPF0 流）
    auto form = app.createForm();
    if (!form.loadFromFile("forms/ScadaStudio.lfm")) {
        std::fprintf(stderr, "LFM load error: %s\n", runtime.lastErrorMessage().c_str());
        return 1;
    }

    // 按控件名取出绑定业务，零布局代码
    auto btnSend = form.find<laz::Button>("BtnConsoleSend");
    auto edCmd   = form.find<laz::Edit>("EdConsoleCmd");
    auto memoOut = form.find<laz::Memo>("ConsoleOutputMemo");

    btnSend.onClick([&]() {
        memoOut.append("scada> " + edCmd.text());
        edCmd.clear();
    });

    app.run();
    return 0;
}
```

## 从源码构建与验证

```powershell
# Windows：一键构建 Win64 + Win32 双架构 DLL、MSVC .lib 导入库、sdk_embedded 静态库与 CMake SDK
.\build.bat -Arch all

# 运行全量 Windows C++17 测试（动态加载 + 导入库 + 单文件静态嵌入 + 1,000 轮 GDI/USER/RSS 泄漏压测）
pwsh -NoProfile -File scripts\run-tests.ps1

# 对任意 .lfm 执行零重编组件清单导出、逐标签页重叠/越界体检与高 DPI PNG 截图（Windows / Linux & macOS）
pwsh -NoProfile -File scripts\lfm-inspect.ps1 examples\scada-studio\forms\ScadaStudio.lfm build\lfm-inspect
bash scripts/lfm-inspect.sh examples/scada-studio/forms/ScadaStudio.lfm build/lfm-inspect
```

```bash
# Linux（x64 或 ARM64，Qt6 / Qt5 / GTK3 / GTK2）：构建 .so + liblazcpp_embedded.a 并在 Xvfb 下运行全量单测、压测与可视化巡检
bash scripts/test-linux.sh qt6
bash scripts/test-linux.sh qt5
LAZARUS_DIR=~/lazarus-5.0rc1 bash scripts/test-linux.sh gtk3
bash scripts/test-linux.sh gtk2

# macOS（Apple Silicon arm64 或 Intel x64，原生 Cocoa）：构建 .dylib + liblazcpp_embedded.a 并运行全量单测、压测与布局巡检
bash scripts/test-macos.sh
```

## 授权

本项目源码链接 Lazarus LCL，采用与 Lazarus LCL 一致的 **Lazarus modified LGPL** 协议（商业闭源软件可自由链接分发，详见 [LICENSE](LICENSE) 与 [COPYING.LGPL](COPYING.LGPL)）。

> 若分发包含 `libQt5Pas.so.1` 或 `libQt6Pas.so.6` 的 Linux Qt5 / Qt6 预编译 `sdk_embedded` 单文件程序，请注意 `libQt5Pas` / `libQt6Pas` 遵循上游 Lazarus `lcl/interfaces/qt5|qt6/cbindings` 的 **GNU LGPL v3** 协议（无静态链接豁免）。商业闭源程序若不希望承担 LGPL v3 §4(d) 重新链接义务，可改用动态链接（`lazcpp::sdk_import` / `lazcpp::sdk`）或改发 Linux **GTK3 / GTK2** 后端。
