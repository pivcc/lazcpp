[English](README.md) | **简体中文**

# lazcpp — 面向 Lazarus LCL 的跨平台 C++11–C++23 与原生 `.lfm` 桌面 GUI 桥接库

[![CI](https://github.com/pivcc/lazcpp/actions/workflows/ci.yml/badge.svg)](https://github.com/pivcc/lazcpp/actions/workflows/ci.yml)
[![Conformance](https://img.shields.io/badge/conformance-lazcpp--lab-2ea44f)](https://github.com/pivcc/lazcpp-lab)
[![C++](https://img.shields.io/badge/C%2B%2B-11%20%7C%2014%20%7C%2017%20%7C%2020%20%7C%2023-00599C)](#快速上手c-sdk)
[![ABI](https://img.shields.io/badge/C%20ABI%20v1-140%20%E5%86%BB%E7%BB%93%E7%AC%A6%E5%8F%B7-blue)](doc/架构设计.md)
[![License](https://img.shields.io/badge/license-Lazarus%20modified%20LGPL-lightgrey)](LICENSE)

轻量级、原生的 **C++ + `.lfm` 跨平台桌面 GUI 框架**（直接基于 **Lazarus LCL（`4.4` 基线；GTK3 为 `5.0 RC1`）/ FPC `3.2.2`**），支持 **Windows（Win64/Win32，MSVC 与 MinGW-w64）**、**Linux（`x86_64` 与 `ARM64`，Qt6 / Qt5 / GTK3 / GTK2 + 欧拉 `openEuler 24.03 LTS`）** 与 **macOS（Apple Silicon 与 Intel，原生 Cocoa）**——**4 行核心 CMake 指令接入**、**C++ 业务开发无需安装 Lazarus/FPC**，整个动态库通过通用 FPC RTTI 冻结在 **140 个正交 C ABI v1 符号**。许可协议：modified LGPL v2 + Lazarus 静态链接豁免（见 [LICENSE](LICENSE) 与 [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md)）。

## 跨平台真实渲染预览（同一份 C++ / `.lfm` 代码，零改动跨三端）

### 纯文本 `.lfm` SCADA Studio（145 组件 / 5 页，同一份 `.lfm` 原生直载）

| Windows 11（Win32） | macOS 15（原生 Cocoa） | Linux（Qt6） |
|---|---|---|
| ![Windows 11 SCADA Studio](doc/images/win11-scada.png) | ![macOS Cocoa SCADA Studio](doc/images/macos-cocoa-scada.png) | ![Linux Qt6 SCADA Studio](doc/images/linux-qt6-scada.png) |

### 跨平台暗黑模式（`Form::applyDarkTheme`）

| Windows 11（Win32 暗黑主题：DWM + 子类化自绘） | macOS 15（原生 Dark Aqua） | Linux Qt6（Qt 调色板 + 样式表） |
|---|---|---|
| ![Windows 11 Dark Workbench](doc/images/win11-workbench-dark.png) | ![macOS Cocoa Dark Workbench](doc/images/macos-cocoa-workbench-dark.png) | ![Linux Qt6 Dark Workbench](doc/images/linux-qt6-workbench-dark.png) |

> Linux **Qt5**、**GTK3**（底层 GDK 原生支持 Wayland 与 X11，内置 `GtkCssProvider` 暗黑 CSS）与 **GTK2** 同样开箱支持暗黑模式。更多 Linux 多后端同 `.lfm` 横向对比图见 [Linux 跨平台实测与后端指南](doc/Linux跨平台实测与后端指南.md#同-lfm-三后端横向渲染对比qt6--qt5--gtk2)。

## 快速上手（C++ SDK）

头文件兼容 **C++11 至 C++23**（MSVC 2019–2026 `/MT` 与 `/MD`、MinGW-w64、GCC、Clang）。使用预编译 SDK 时**无需安装 Lazarus 或 FPC**。

### 4 行核心 CMake 接入

```cmake
cmake_minimum_required(VERSION 3.15)
project(myapp LANGUAGES CXX)
find_package(lazcpp CONFIG REQUIRED)              # -DCMAKE_PREFIX_PATH=<repo>/build/sdk
add_executable(myapp main.cpp)                    # Windows 隐藏控制台可加 WIN32 并配 /ENTRY:mainCRTStartup (MSVC) 或 -mwindows (MinGW)
target_link_libraries(myapp PRIVATE lazcpp::sdk_import)
# 四种接入模式任选其一（C++ 业务代码零改动）：
# - lazcpp::sdk_import   : 导入库/直接链接动态库（默认，体积最小）
# - lazcpp::sdk_static   : 原生真静态链接（零外置 lazcpp 库、零运行期解压；Linux Qt 后端仍动态链接 libQt*Pas）
# - lazcpp::sdk_embedded : 自包含单文件分发（内嵌压缩运行时，可搭配 MSVC /MT 或 MinGW -static）
# - lazcpp::sdk          : 动态加载 lazcpp.dll / liblazcpp.so / liblazcpp.dylib（支持 UTF-8/中文路径）
lazcpp_configure_app(myapp)
# 可选应用打包助手（省略时保持兼容旧用法）：
# lazcpp_configure_app(myapp APP_ICON assets/app.ico) # Windows 图标（MSVC 与 MinGW 均支持）
# lazcpp_configure_app(myapp MACOS_BUNDLE BUNDLE_ID com.example.myapp APP_ICON assets/app.icns)
```

### 方式一：纯 C++ 代码构建

```cpp
#include "lazcpp.hpp"

int main() {
    laz::Runtime runtime;
    auto app = laz::Application::instance();
    app.title("Hello lazcpp").initialize();

    auto form = app.createForm();
    form.caption("Hello lazcpp").clientSize(420, 180).center();

    auto edit = form.add<laz::Edit>("world").bounds(20, 20, 380, 26);
    auto btn  = form.add<laz::Button>("Greet").bounds(20, 64, 120, 30);
    btn.onClick([&]() {
        laz::Application::showMessage("Hello, " + edit.text() + "!");
    });

    app.run();
    return 0;
}
```

### 方式二：纯文本 `.lfm` 界面 + 纯 C++ 业务逻辑

```cpp
#include "lazcpp.hpp"
#include <cstdio>

int main() {
    laz::Runtime runtime;
    auto app = laz::Application::instance();
    app.initialize();

    // 原生直载纯文本 .lfm（自动忽略 Lazarus IDE 设计期事件占位符，亦兼容二进制 TPF0 流）
    auto form = app.createForm();
    if (!form.loadFromFile("forms/ScadaStudio.lfm")) {
        std::fprintf(stderr, "LFM load error: %s\n", runtime.lastErrorMessage().c_str());
        return 1;
    }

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

## 核心特性

- **140 个冻结 C ABI v1 符号与四档按需裁剪**：通过 FPC `TypInfo` 通用 RTTI 反射 + 单入口声明式方法分发，避免大量重复导出函数；四档构建（`minimal` / `-ScanDir` / `lcl-all` / `full`）实测体积为 Windows DLL **3.09–7.11 MB**、Linux `.so` **4.13–9.80 MB**（`x64`/`ARM64`；`qt5`/`gtk2`/`gtk3` 为 `GLIBC_2.34` 基线，`qt6` 在 Ubuntu 24.04 构建）、macOS Cocoa `.dylib` **3.45–5.16 MB**（`arm64`/`x64`，`minimal`–`lcl-all`）。详细体积表见 [构建与发布](doc/构建与发布.md)。
- **强类型 C++11–C++23 SDK 与 `3rd-party/` 清单式插件**：手写核心头 `include/lazcpp.hpp` + 自动生成 `include/lazcpp_widgets.hpp`（**104 类：103 内置 + 1 插件、100 个 `enum class`、3,390 个 RTTI 属性/事件、52 个展开后的声明式方法绑定（40 条原始声明，不含 `full`）**），并提供 `include/lazcpp/widgets/` 下 9 个分类头文件 + `enums.hpp` 加速单文件编译。第三方 Pascal LCL 控件只需放入 `3rd-party/<name>/` 并编写简短 `lazcpp_plugin.json` 即可自动接入（无需手写 C 导出，内置 `TLazLedGauge`）。开发期可选开启 `laz::Runtime::setErrorHandler(...)` / `LAZCPP_STRICT_RTTI` 捕获 RTTI 拼写与类型错误。
- **纯文本 `.lfm` 人机共编与视觉自检**：人可用 Lazarus IDE 拖拽布局，AI 可直接编辑同一份纯文本 `.lfm`（无需重编 C++即可加载生效），配合 `scripts/lfm-inspect.ps1`（Windows）/ `scripts/lfm-inspect.sh`（Linux/macOS）完成逐标签页重叠/越界巡检与高 DPI PNG 截图。
- **生命周期防护与独立验证套件（[`pivcc/lazcpp-lab`](https://github.com/pivcc/lazcpp-lab)）**：
  - 内置重入安全事件槽（压测门禁下无持续泄漏）、`AliveToken` + `postToUI` 跨线程投递、C++ 异常 FFI 防火墙与跨后端 `LC_NUMERIC=C` 保护。
  - 在推送至 `main`/`master`/`v*` 标签、PR 与手动触发时由 **11 个 push/PR 构建/冒烟 CI 任务**（打 tag 时另加 `publish-release`，定时/手动触发另加 `windows-plugin-and-full-matrix`，共 13 个定义任务；`v1.5.0` 另新增 Linux Qt5 `full` 回归任务）与独立黑盒验证仓库 **[`pivcc/lazcpp-lab`](https://github.com/pivcc/lazcpp-lab)**（140/140 C ABI 覆盖门禁、103 类 RTTI 穷举、混沌模糊测试、ASan/UBSan/TSan、HiDPI、纯 Wayland Weston、ABI v1 向前兼容与长时 GDI/USER/FD/RSS 压测）联合校验。详细压测读数见 [Linux 跨平台实测与后端指南](doc/Linux跨平台实测与后端指南.md)。

## 分发模式选型与客观边界

- **四种接入模式如何选择（`sdk_import` / `sdk_static` / `sdk_embedded` / `sdk`）**：
  - **`lazcpp::sdk_import`** *（默认模式）*：将 `lazcpp.dll` / `liblazcpp.so` / `liblazcpp.dylib` 与主程序同目录打包分发（Windows DLL 内置 PE `VERSIONINFO`），构建配置少，便于动态链接替换与合规。
  - **`lazcpp::sdk_static`** *（三端原生真静态链接：Windows Win64/Win32、Linux `x64`/`ARM64`、macOS `arm64`/`x64`）*：直接将 `lazcpp_static.lib` / `liblazcpp_static.a` 静态编入可执行程序，**零外置 `lazcpp` 动态库、零运行期临时目录解压**。可选组件组（`ext`、`grids`、`datetime`、`dialogs`、`shell`、`lazctrls`、`storage`、`printers`、`synedit`、`tachart`、`3rd-party`）按需惰性注册并在未使用时由链接器自动裁剪（`full` 预设 `button_only` 实测：Win64 MSVC `/MT` `8.26 MB → 4.72 MB` **`-42.9%`**，Linux Qt5 `strip` `9.43 MB → 3.80 MB` **`-59.7%`**；若需运行期加载未扫描 `.lfm` 可调用 `lazcpp_enable_static_eager_all(<target>)`）。Windows 上同一份 `x64` `.lib` 支持 MSVC（`/MT`、`/MTd`、`/MD`、`/MDd`）、`clang-cl` + `lld-link` 与 MinGW-w64（已剥离 `RT_VERSION`，避免与宿主资源冲突）；macOS 避免临时 `.dylib` 加载，适配 Hardened Runtime `.app` 签名（CMake 自动启用 `-Wl,-ld_classic`；`lazcpp` 主仓 CI 运行未签名 `static_smoke`，Hardened Runtime 签名由 `lazcpp-lab` 覆盖验证）。
  - **`lazcpp::sdk_embedded`**：将压缩后的运行时（`.lib`/`.a` 约 **1.08–2.54 MB**）内嵌进单文件可执行程序，启动时 CRC32 校验原子展开（Linux 优先 `memfd_create` 内存加载，失败再回退磁盘缓存）。在受限目录环境中可通过环境变量 `LAZCPP_EMBED_CACHE_DIR` 指定缓存目录，或直接改用 `lazcpp::sdk_static` / `lazcpp::sdk_import`。
  - **`lazcpp::sdk`**：运行期动态加载 `lazcpp.dll` / `liblazcpp.so` / `liblazcpp.dylib`（不绑导入库，支持 UTF-8/中文路径与显式指定库路径），适合插件宿主、按需延迟加载或动态库缺失时的优雅降级。
- **图像头预检边界（`laz_image_load_file`）**：通过单次 `TFileStream` 按魔数（忽略伪造扩展名）校验文件大小（上限 128 MiB）、尺寸（上限 16384 px / 64 MP）及 BMP DIB 头 / `biClrUsed` / `INT32_MIN` 边界，当前覆盖 **BMP、PNG、GIF**。`.lfm` 内嵌图像（`Picture.Data`/`Glyph.Data`/`Icon.Data`/`ImageList`）与其他格式（JPEG/TIFF/ICO/PNM/XPM）暂未做尺寸预检；请勿加载不可信来源的 `.lfm` 文件。
- **第三方许可告知**：见 [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md)（列明 FPC、Lazarus LCL/可选包与 LGPL v3 `libQt5Pas`/`libQt6Pas` 在 `sdk_import`、`sdk_static` 及 `sdk_embedded` 下的合规差异；Linux Qt 下 `sdk_static` 仍动态链接 `libQt*Pas`）。
- **C ABI 演进原则与客观边界**：
  - **老的不动、新的追加（Additive-only）**：v1.x 系列内保持现有 140 个 C ABI v1 导出签名、`LazVal`/`LazAbiInfo` 结构体布局与枚举值不变，使 `v1.1.0` 等既有二进制继续链接新版动态库。新控件/新能力优先走通用 RTTI 与 `laz_call_method`；未来确有刚需的强类型回调只做向后兼容追加。
  - **关于跨平台加固（FAQ）**：LCL 的稳定性口碑建立在「单一 Pascal `.exe` + Win32/GTK2 主力后端 + 编译期静态 `.lfm`」假设之上；`lazcpp` 将其封装为 C++ 库并横跨 6 套后端、外来 `std::thread`、`processMessages()` 轮询、动态主题与运行期 `.lfm` 解析后暴露的边界问题，会按发现逐项修复并沉淀为 `lazcpp` 与 `lazcpp-lab` 的回归测试。
  - 聚焦独立轻量级桌面工具（经典 Win32 / Cocoa / Qt / GTK 原生观感与 AI 纯文本 `.lfm` 共编场景），不自带 CSS/QML 动效引擎。
  - **单进程单 `Runtime` / 单主事件循环模型**：继承自 LCL / Win32 / Cocoa / Qt / GTK 架构，不适合在同一进程内挂载多套独立 GUI 运行时或作为第三方 DAW/宿主 UI 插件。
  - 需要 Web 仪表盘或 GPU 视口时，Windows 侧可通过 `Panel::hwnd()`（Windows 返回原生 `HWND`，Unix 返回后端控件句柄 `TQtWidget*`/`PGtkWidget*`/`NSView*`）嵌入 WebView2 / DirectX / OpenGL，或使用 `PaintBox` + `Canvas` 自绘、在 `3rd-party/` 接入 `BGRAControls`。

## 文档导航

| 中文文档 | English | 用途 |
|---|---|---|
| [doc/架构设计.md](doc/架构设计.md) | [architecture.md](doc/en/architecture.md) | **核心规范**：5 层架构、ABI v1、通用 RTTI 引擎、重入安全事件槽、`AliveToken` 与 `.lfm` 直载 |
| [doc/AI_GUIDE.md](doc/AI_GUIDE.md) | [AI_GUIDE.md](doc/en/AI_GUIDE.md) | 给 AI / Coding Agent 与 C++ 开发者的高密度速查手册（4 行 CMake、精准 API、`.lfm` 规范与视觉自检） |
| [doc/LFM内嵌与绑定.md](doc/LFM内嵌与绑定.md) | [lfm-embedding.md](doc/en/lfm-embedding.md) | 构建期强类型 `.lfm` 绑定（`lfm2hpp.py`）、`lazcpp_add_lfm`、内嵌与混淆包装钩子 |
| [doc/选型与迁移.md](doc/选型与迁移.md) | [evaluation-and-migration.md](doc/en/evaluation-and-migration.md) | C++ 友好度客观评价、`lcl-all` 104 类（`full` 119 个内置类）与 3rd-party 清单、Qt/wxWidgets 对标与迁移建议 |
| [doc/Linux跨平台实测与后端指南.md](doc/Linux跨平台实测与后端指南.md) | [linux-backends.md](doc/en/linux-backends.md) | **Linux 跨平台与多后端压测实测**：Qt6 / Qt5 / GTK3 / GTK2 对比、openEuler 与 Win11 压测报告与避坑清单 |
| [doc/第三方控件接入.md](doc/第三方控件接入.md) | [third-party-controls.md](doc/en/third-party-controls.md) | `3rd-party/` 清单式插件接入规范、内置 `TLazLedGauge` 范例与开源控件集成 |
| [doc/构建与发布.md](doc/构建与发布.md) | [build-and-release.md](doc/en/build-and-release.md) | Win64/Win32、Linux（x64/ARM64）与 macOS（ARM64/x64）构建、档位裁剪、`sdk_embedded` 与 CI 发布 |
| [AGENTS.md](AGENTS.md) | — | 面向 Coding Agent 的仓库快速指引 |
| [examples/single-exe/](examples/single-exe/README.md) | — | **`lazcpp::sdk_embedded` 单文件分发示例**（Win64 MSVC `/MT` & MinGW `-static`、Linux `memfd`、macOS Cocoa） |
| [examples/workbench/](examples/workbench/README.md) | — | 纯 C++ 三栏自适应工作台示例（含跨平台暗黑模式、Canvas 波形与巡检） |
| [examples/scada-studio/](examples/scada-studio/README.md) | — | 纯文本 `.lfm` + C++ 145 组件 / 5 标签页工业监控中心样板 |

## 从源码构建与验证

```powershell
# Windows：一键构建 Win64 + Win32 双架构 DLL、MSVC .lib 导入库、sdk_embedded 静态库与 CMake SDK
.\build.bat -Arch all

# 运行全量 Windows C++ 测试（动态加载 + 导入库 + 单文件静态嵌入 + 1,000 轮 GDI/USER/RSS 泄漏压测）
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
