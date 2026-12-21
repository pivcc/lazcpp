[English](en/linux-backends.md) | **简体中文**

# Linux 跨平台实测与 Qt6 / Qt5 / GTK2 / GTK3 后端指南

`lazcpp` 采用同一套原生 LCL 源码与冻结的 **140 导出 C ABI**，除 Windows（Win64 / Win32）外，已原生支持 Linux `x86_64` 与 `ARM64` 产出 `liblazcpp.so`、`liblazcpp_embedded.a` 与（传 `--static`）`liblazcpp_static.a`，并在 **Ubuntu 26.04.1 LTS (WSL2)**、**Alibaba Cloud Linux 4 (`glibc 2.38`, `GCC 12.3.0`, `Qt 5.15.11`)**、**Ubuntu 24.04 CI (`Lazarus 3.0`)** 与 **Debian 13 (`Lazarus 4.0`, `GCC 14.2`)** 多发行版/多 Lazarus 版本环境下完成编译与测试验证（含 [tests/test_stress.cpp](../tests/test_stress.cpp) 压测与可视化截图）。

---

## 1. 四套 Linux 后端实测总览

> 测试环境：GitHub Actions (`ubuntu:22.04` `GLIBC_2.34` 基线 + `ubuntu-24.04` + `openeuler:24.03-lts`，`x86_64` & `ARM64`) 与 WSL2 Ubuntu 26.04.1 LTS / Lazarus `4.4` / FPC `3.2.2` / `g++` C++17 / Xvfb `1920x1080x24`。

| 后端 | `minimal` 体积 (23 类) | `lcl-all` + `3rd-party` 体积 (104 类) | `sdk_embedded` `.a` | C++17 单测与压测 | `ScadaStudio.lfm` (145 组件 / 5 Tab) | 适用场景 |
|---|---:|---:|---:|---|---|---|
| **Linux Qt6** | **4.31 MB** (`x64`) / **4.67 MB** (`ARM64`) | **6.90 MB** (`x64`) / **7.40 MB** (`ARM64`) | **2.54 MB** (`x64`, 含 `libQt6Pas.so.6`) | **全部 PASS**（`dlopen`、直接链接、`memfd`、`disk`、全量压测） | **5/5 Tab `issues=0`**，Qt6 Fusion 渲染与 HiDPI 缩放 | 较新桌面发行版（Ubuntu 24.04+ / Arch / Fedora） |
| **Linux Qt5** | **4.13 MB** (`x64`) / **4.52 MB** (`ARM64`) | **6.78 MB** (`x64`) / **7.28 MB** (`ARM64`) | **2.44 MB** (`x64`, 含 `libQt5Pas.so.1`) | **全部 PASS**（含 `openEuler 24.03 LTS` 零依赖冒烟、全量压测） | **5/5 Tab `issues=0`**，`GLIBC_2.34` 导入上限 | 兼容较老 glibc / 企业及信创发行版 |
| **Linux GTK2** | **4.39 MB** | **6.78 MB** | **1.89 MB** | **全部 PASS**（`dlopen`、直接链接、`memfd`、`disk`、全量压测） | **5/5 Tab `issues=0`**，零 Qt 依赖、零控制台警告 | 老发行版 / 无 Qt 依赖环境 |
| **Linux GTK3** *(Lazarus 5.0 RC1)* | **4.39 MB** (`x64`) / **4.82 MB** (`ARM64`) | **7.05 MB** (`x64`) / **7.60 MB** (`ARM64`) | **1.94 MB** (`x64` & `ARM64`, 零 QtPas) | **全部 PASS**（`dlopen`、直接链接、`memfd`、`disk`、`openEuler` 冒烟、全量压测） | **5/5 Tab `issues=0`**，内置紧凑 CSS 与 `GtkCssProvider` 暗黑主题 | 现代 GTK3 / 零 QtPas 依赖（Wayland 与 X11） |
| *(对照)* Windows Win64 | 3.09 MB | 4.74 MB | 1.57 MB | 全部 PASS（Win64 + Win32 + MinGW-w64、全量压测） | 5/5 Tab `issues=0` | Windows 桌面对照 |

### 同 `.lfm` 三后端横向渲染对比（Qt6 / Qt5 / GTK2）

以下三张截图来自**完全相同的纯文本 `examples/scada-studio/forms/ScadaStudio.lfm`**（145 个控件、5 个 Tab、实时双通道 `Canvas` 示波器，由 GitHub Actions 无头 Xvfb 自动巡检 `issues=0` 并截取）：

| Linux Qt6 (`libQt6Pas` · Fusion) | Linux Qt5 (`libQt5Pas` · `GLIBC_2.34`) | Linux GTK2 (零 Qt 依赖) |
|---|---|---|
| ![Linux Qt6 SCADA](images/linux-qt6-scada.png) | ![Linux Qt5 SCADA](images/linux-qt5-scada.png) | ![Linux GTK2 SCADA](images/linux-gtk2-scada.png) |

#### `lazcpp::sdk_embedded` 自包含单文件实机渲染预览

| Linux Qt6（`sdk_embedded`，`memfd_create`） | Linux Qt5（`sdk_embedded`，`memfd_create`） |
|---|---|
| ![Linux Qt6 Single-Binary](images/linux-qt6-single-exe.png) | ![Linux Qt5 Single-Binary](images/linux-qt5-single-exe.png) |

### 1.1 独立 Linux 云主机（Alibaba Cloud Linux 4）+ Windows 11 全量压测与泄漏实测

> 历史实测快照（压测套件升级前的 `26/26`、`27/27` 基线；Alibaba Cloud Linux 4 当时使用 Lazarus 4.4）：运行 [tests/test_stress.cpp](../tests/test_stress.cpp) 当时为 8 线程 2000 次 `postToUI`+`AliveToken`、300 轮循环、100 帧折线测速、10 万行虚拟 `ListView` 与 1 MB UTF-8 模糊测试（当前版本已升级为 16 线程 / 8,000 次 / 1,000 轮 / 200 帧（macOS 25 帧）/ 50 万行 / 2 MB UTF-8）。

| 平台与后端 | `lcl-all` 体积 (140 导出) | 压测结果 | 300 轮循环耗时 | C++ 回调泄漏 | 资源句柄泄漏 (FD / GDI / USER) | 300 轮 RSS 增量 | `320×240 blitRgba` + 500 点折线 | 10 万行虚拟 `ListView` 设置 |
|---|---|---|---|---|---|---|---|---|
| **Alibaba Linux 4 · Qt5** | **6.92 MB**（tar.gz 2.1 MB） | **26/26 PASS** | 57.1 ms（0.19 ms/窗体） | `1 → 1` (**0**) | FD: `9 → 9` (**0**) | **+0.008 MB** | **379.8 FPS** (`2.63 ms`) | `0.006 ms` (`onDataHits=30` 真虚拟化) |
| **Alibaba Linux 4 · GTK2** | **6.78 MB**（tar.gz 2.1 MB） | **26/26 PASS** | 79.0 ms（0.26 ms/窗体） | `1 → 1` (**0**) | FD: `9 → 9` (**0**) | **+0.004 MB** | **1095.8 FPS** (`0.91 ms`) | `0.004 ms`（注：GTK2 TreeView 初始布局遍历行数较多） |
| **Alibaba Linux 4 · GTK3** | **6.59 MB** | **26/26 PASS** | 58.8 ms（0.20 ms/窗体） | `1 → 1` (**0**) | FD: `8 → 8` (**0**) | **0.000 MB** | **53.2 FPS** (`18.81 ms`) | `0.003 ms` |
| **Windows 11 · Win64** | **4.74 MB**（zip 3.1 MB） | **27/27 PASS** | 80.5 ms（0.27 ms/窗体） | `1 → 1` (**0**) | **GDI `11→11` (0) / USER `5→5` (0)** | **0.000 MB** | **590.7 FPS** (`1.69 ms`) | `0.004 ms` (`onDataHits=10` 真虚拟化) |
| **Windows 11 · Win32 (x86)** | **3.48 MB** | **27/27 PASS** | 67.5 ms（0.22 ms/窗体） | `1 → 1` (**0**) | **GDI `11→11` (0) / USER `5→5` (0)** | **0.000 MB** | **462.5 FPS** (`2.16 ms`) | `0.003 ms` (`onDataHits=10` 真虚拟化) |

> **实测洞察**：
> 1. **RHEL / Alibaba Cloud Linux / Rocky 系安装要点**：若发行版仓库不含 `fpc`/`lazarus`/`qt5pas`，可直接安装 SourceForge 官方 Lazarus 4.4 x86_64 RPM（`fpc-laz-3.2.2`、`fpc-src-laz-3.2.2`、`lazarus-project-4.4`），并安装 `qt5-qtbase-devel qt5-qtx11extras-devel` 后在 `/usr/share/lazarus/lcl/interfaces/qt5/cbindings` 执行 `qmake-qt5 Qt5Pas.pro && make -j$(nproc) && make install && ldconfig` 即可产出本机匹配 Qt 5.15 的 `libQt5Pas.so.1`。
> 2. **十万行虚拟 `ListView` 后端差异**：Windows Win32（`onDataHits=10`）与 Linux Qt5（`onDataHits=30`）均为严格的按可视区按需回调；GTK2 的 `GtkTreeView` 在首次布局时会触发全量行高探测回调，超大列表场景下 Linux 推荐优先使用 **Qt5** 后端。

### 选型结论

1. **Linux 通用兼容场景优先考虑 `qt5`**：在实测中 145 个工业控件 5 个标签页均 `issues=0`，`minimal` 裁剪后为 **4.13 MB**，10 万行虚拟列表按可视区虚拟化（`onDataHits=30`），且 `lazcpp::sdk_embedded` 自动内置 `libQt5Pas.so.1`（目标机器无需预装 `libqt5pas`）。
2. **追求极简依赖或兼容老 Linux 发行版选 `gtk2`**：零 Qt 依赖、零 GTK 控制台警告、控件行为与 Windows Win32 高度一致、145 个控件全绿零重叠。
3. **现代 GTK3 / 零 QtPas 依赖选 `gtk3`（Lazarus 5.0 RC1）**：自 `v1.1.0` 起已基于 Lazarus 5.0 RC1 补齐 x64 & ARM64 CI 与 `openEuler 24.03 LTS` 冒烟，`ScadaStudio` 5/5 Tab `issues=0`，内置紧凑控件 CSS 与 `GtkCssProvider` 暗黑主题，单文件内嵌库仅 **1.94 MB** 且无 LGPL v3 `libQt*Pas` 绑定依赖。**注意**：洁净 Ubuntu / Debian 终端机器运行 GTK3 产物需确保安装 `libgtk-3-0` 与 `libharfbuzz-gobject0`（`libharfbuzz-gobject.so.0`）。

---

## 2. Ubuntu / WSL2 环境安装与一键构建测试

### 2.1 安装编译与运行依赖（Ubuntu / Debian）

```bash
sudo apt update && sudo apt install -y \
  g++ cmake ninja-build python3 pkg-config \
  lazarus lazarus-src fpc lcl-gtk2 lcl-qt5 \
  libgtk2.0-dev libgtk-3-dev libqt5pas-dev \
  xvfb imagemagick scrot x11-utils fonts-wqy-zenhei
```

> 若仅需单后端（如只编 Qt5），可只安装对应开发包（`lcl-qt5 libqt5pas-dev` 或 `lcl-gtk2 libgtk2.0-dev`）。

### 2.2 构建 `liblazcpp.so`（支持四后端、四档预设与 `--scan-dir` 自动树摇）

```bash
# 构建 Qt6 / Qt5 / GTK2 / GTK3（传 --static 额外构建 liblazcpp_static.a）
bash scripts/build-linux.sh --ws qt5 --preset lcl-all

# 构建 GTK2 / GTK3 完整版
bash scripts/build-linux.sh --ws gtk2 --preset lcl-all
bash scripts/build-linux.sh --ws gtk3 --preset lcl-all

# 最小化裁剪构建（仅 23 个核心类，约 4.13~4.39 MB，自动排除 3rd-party）
bash scripts/build-linux.sh --ws qt5 --preset minimal

# 按业务目录自动树摇裁剪（仅保留扫描到的控件，如 ScadaStudio 34–35 类仅 5.24 MB）
bash scripts/build-linux.sh --ws qt5 --scan-dir examples/scada-studio

# 全功能重型包（含 SynEdit + TAChart + Printers，119 内置 + 1 插件，约 9.80 MB）
bash scripts/build-linux.sh --ws qt5 --preset full

# 打包 Linux 分发压缩包（产出 build/artifacts/lazcpp-v<version>-linux-x64-<ws>.tar.gz + .sha256）
bash scripts/package-linux.sh qt6
bash scripts/package-linux.sh qt5
bash scripts/package-linux.sh gtk3
bash scripts/package-linux.sh gtk2
```

### 2.3 运行全量自动化单测与无头截图体检

```bash
# 一键完成：编译 liblazcpp.so -> 跑 dlopen & 直接链接双模式 C++17 单测 -> 编跑 workbench 与 ScadaStudio 5 Tab 体检截图
bash scripts/test-linux.sh qt6
bash scripts/test-linux.sh qt5
bash scripts/test-linux.sh gtk3
bash scripts/test-linux.sh gtk2
```

产物与截图输出在 `build/linux-test/<ws>/`（包含 `workbench.png` 和 `scada/tab0.png` ~ `tab4.png`）。

### 2.4 CMake 接入 Linux 工程（与 Windows 完全同一份 `CMakeLists.txt`）

`cmake/lazcppConfig.cmake` 已自动识别 Linux 平台并提供**四种**接入目标（C++ 源码零改动）：
- `lazcpp::sdk` / `lazcpp::sdk_import`：自动定位 `liblazcpp.so`、链接 `dl` 与 `pthread`，`lazcpp_configure_app` 自动设置 `$ORIGIN` RPATH 并拷贝 `.so`；
- **`lazcpp::sdk_static`（原生真静态链接，传 `--static` 构建）**：直接链接 `liblazcpp_static.a`，**零外置 `liblazcpp.so`、零运行期临时解压**；
- **`lazcpp::sdk_embedded`（单文件静态嵌入）**：链接 `liblazcpp_embedded.a`（**Qt5/Qt6 自动一并内嵌 `libQt5Pas.so.1` / `libQt6Pas.so.6` + `liblazcpp.so`，Qt5 压缩为 2.44 MB，GTK2 仅 1.89 MB**），`lazcpp_configure_app` 自动跳过 `.so` 拷贝，产出约 **2.7 MB** 的独立单文件可执行程序；运行期优先通过 Linux `memfd_create` 纯内存加载（零落盘），受限环境自动降级至 `$XDG_CACHE_HOME/lazcpp/<tag>/` 原子缓存（亦支持环境变量 `LAZCPP_EMBED_MODE=disk` 与 `LAZCPP_EMBED_CACHE_DIR`）。

```bash
cmake -S examples/scada-studio -B build/linux-scada -G Ninja -DCMAKE_BUILD_TYPE=Release
cmake --build build/linux-scada
./build/linux-scada/lazcpp_scada_studio
```

---

## 3. 实测发现并已内置修复的 6 项跨平台问题

| # | 影响后端 | 实测现象与根因 | `lazcpp` 内置修复位置 |
|---|---|---|---|
| 1 | **Qt5 / Qt6** | 进程退出时 `TQtWidgetSet.Destroy` 调用 `QtDefaultContext.Free`，因惰性单例为 `nil` 而在析构阶段新建 `QPixmap/QPainter` 导致 `libQt5Gui` 段错误 | [src/laz_ops.pas](../src/laz_ops.pas)：在 `laz_app_init`（`{$IF DEFINED(LCLQT5) OR DEFINED(LCLQT6)}`）预初始化 `QtDefaultContext` 与 `QtScreenContext` |
| 2 | **Qt5 / Qt6** | Linux ELF `.fini_array` 析构顺序导致 `libQt5Core/libQt6Core` 的静态对象与 `QThreadStorage` 先于 `liblazcpp.so` 的 `TQtWidgetSet.Destroy` 销毁，触发 `QStatusBar::reformat()` 或 `QImage::paintEngine()` 段错误；此外 `dlclose()` 卸载 Qt/GTK 动态库会引发 `atexit` 崩溃 | [include/lazcpp.hpp](../include/lazcpp.hpp) 与 [src/laz_rtti.pas](../src/laz_rtti.pas)：Linux 下 `dlopen` 附加 `RTLD_NODELETE`，并在 `laz::Runtime` 析构（`main()` 返回前）释放 `laz_app_main_form()` 并触发 `__laz_teardown` 提前析构 Qt5/Qt6 `WidgetSet` 与 `Screen`（`full` 档位下提前释放 `IDEIntf` 布局全局对象） |
| 3 | **Qt5 / Qt6 `memfd`** | `sdk_embedded` 预载完 `libQt5Pas.so.1` / `libQt6Pas.so.6` 后若立刻关闭 `memfd`（fd=3），下一个 `memfd_create` 会复用 fd=3，导致 `dlopen("/proc/self/fd/3")` 命中 glibc DSO 缓存而未真正加载 `liblazcpp.so` | [include/lazcpp_embedded.hpp](../include/lazcpp_embedded.hpp)：保持所有 `memfd` 描述符打开，待全部 `dlopen` 完成后再统一关闭 |
| 4 | **GTK3** | Lazarus 4.4 上游 `gtk3widgets.pas` 中 `TGtk3SpinEdit.CreateWidget` 将 `TFloatSpinEdit` 强转为 `TCustomSpinEdit`（`Round(Increment)=0` 导致 GTK3 segfault） | [src/laz_rtti.pas](../src/laz_rtti.pas) 与 [src/laz_lfm.pas](../src/laz_lfm.pas)：仅在 `{$IFDEF LCLGTK3}` 且 `{$IF lcl_major < 5}` 下对 `TCustomFloatSpinEdit` 的 `< 1.0` 步长安全钳制为 `1.0`（不影响 Win32/GTK2/Qt5/Qt6 或 Lazarus 5.x） |
| 5 | **GTK3 / WSLg** | WSL2 默认导出 `WAYLAND_DISPLAY=wayland-0`，导致 GTK3 绕过 `xvfb-run` 渲染到 WSLg Wayland 并叠加 150% 缩放，致使 Xvfb 截屏全黑；且 GTK3 帧时钟异步绘制需等待多轮消息泵 | [scripts/test-linux.sh](../scripts/test-linux.sh) 统一 `env -u WAYLAND_DISPLAY GDK_BACKEND=x11 QT_QPA_PLATFORM=xcb`；[include/lazcpp_inspect.hpp](../include/lazcpp_inspect.hpp) Linux `capturePng()` 截屏前自动刷新帧时钟 |
| 6 | **GTK2 / GTK3** | Linux 默认无衬线字体略宽于 Windows `Segoe UI`，导致紧凑型下拉框（`Kalman 2nd-Order`）与标签偏挤；GTK3 Adwaita 主题强制输入框最小高度为 `34px` | 放宽 [examples/scada-studio/forms/ScadaStudio.lfm](../examples/scada-studio/forms/ScadaStudio.lfm) 中 `Calibration Date` / `Signal Filter` 宽度，调整 [tests/test_lazcpp.cpp](../tests/test_lazcpp.cpp) 表单行距以四平台统一 `issues=0` |

---

## 4. GTK3 版本说明与跨平台 `.lfm` 编写建议

- **GTK3 请使用 Lazarus 5.0 RC1+**：自 `lazcpp v1.1.0` 起，Linux GTK3（x64 / ARM64）均基于 **Lazarus 5.0 RC1** 构建并在 CI 验证，`TMainMenu`、`TStatusBar`、`TFloatSpinEdit` 与 `ScadaStudio` 5/5 Tab 均通过 `issues=0`，且 `lazcpp` 在启动时内置紧凑控件 CSS 并提供 `GtkCssProvider` 暗黑主题。
- **若使用旧版 Lazarus 4.4 构建 GTK3**，上游仍存在已知局限：`TMainMenu` 不渲染、`TStatusBar` 面板文字缺失、以及 `TPageControl` 标签 `&&` 未转义（`TFloatSpinEdit` 小数步长钳制仅在 `{$IFDEF LCLGTK3}` 且 `{$IF lcl_major < 5}` 下启用，对 Lazarus 5.0 RC1 不生效）。

### 跨平台 `.lfm` 布局最佳实践

- 优先使用 **`Align` + `BorderSpacing` + `ChildSizing`** 弹性布局，减少硬编码坐标；
- 为 `TLabel` / `TComboBox` 预留约 **15%~20%** 的横向文字冗余，以兼容 Windows `Segoe UI` 与 Linux `DejaVu Sans` / `WenQuanYi` 字体宽度差异；
- 若需兼容 GTK3 Adwaita 主题，表单行距（`rowHeight + gap`）建议不小于 **36px**，按钮水平间距不小于 **12px**；
- 在无窗口管理器的 Xvfb 无头截屏环境下，建议设置 `Position = poDesigned` 与固定 `Left`/`Top`（避免 GTK2 `poScreenCenter` 偏移），并在 `laz::inspect::capturePng()` 前先调用 `form.show()`；另外无 WM 的 Xvfb 不绘制系统标题栏（但 `.lfm` 根窗体的 `Caption` 仍会正常写入 `form.caption()` 与 X11 `WM_NAME`）；
- Linux 生产发布可按目标发行版库依赖选择 **`qt6`**、**`qt5`**、**`gtk3`**（Lazarus 5.0 RC1）或 **`gtk2`** 后端。
