[English](en/AI_GUIDE.md) | **简体中文**

# lazcpp C++17 & LFM AI 速查手册（精简上下文版）

> 专为 AI / Coding Agent 与 C++ 开发者编写 Windows（Win64 / Win32）、Linux（`x86_64`/`ARM64` Qt6 / Qt5 / GTK3 / GTK2）和 macOS（`arm64`/`x64` Cocoa）原生桌面界面设计。全文仅列真实存在的精准 API 与规则，禁止猜测未列出的方法名。

## 1. 4 行核心 CMake 指令接入

先运行根目录 `.\build.bat -Arch all`（若需 `sdk_static` 加 `-Static`；Linux 下 `bash scripts/build-linux.sh --ws qt6|qt5|gtk3|gtk2 [--static]`；macOS 下 `bash scripts/build-macos.sh [--static]`）生成 `build/sdk/`，外部工程即可一键接入（自动带 `/utf-8`、PerMonitorV2 高 DPI + ComCtl32 v6 清单、RPATH 与运行库部署）：

```cmake
cmake_minimum_required(VERSION 3.15)
project(myapp LANGUAGES CXX)
find_package(lazcpp CONFIG REQUIRED)              # -DCMAKE_PREFIX_PATH=<repo>/build/sdk
add_executable(myapp main.cpp)                    # Windows 隐藏控制台加 WIN32 并配 /ENTRY:mainCRTStartup (MSVC) 或 -mwindows (MinGW)
target_link_libraries(myapp PRIVATE lazcpp::sdk_import) # 或 lazcpp::sdk / lazcpp::sdk_static（真静态）/ lazcpp::sdk_embedded（单文件静态嵌入）
lazcpp_configure_app(myapp)
```

> 使用 `lazcpp::sdk_static` 时原生静态编入 `lazcpp_static.lib` / `liblazcpp_static.a`（**零外置动态库、零运行期解压**，可选组件组自动按需裁剪，适用于严格杀软与 macOS Hardened Runtime 环境；需运行期加载未扫描 `.lfm` 时加 `lazcpp_enable_static_eager_all(myapp)`）。使用 `lazcpp::sdk_embedded` 时，`lazcpp_configure_app` 自动跳过拷贝 `lazcpp.dll`/`liblazcpp.so`，生成**独立单文件可执行程序**（Windows 约 1.7~2.0 MB 且同时兼容 `/MT` 与 `/MD`；Linux Qt5 自动一并内嵌 `libQt5Pas.so.1` 且优先 `memfd_create` 纯内存加载，不可用时自动降级磁盘缓存，可用 `LAZCPP_EMBED_MODE=disk` / `LAZCPP_EMBED_CACHE_DIR=...` 覆盖）。

## 2. 五条铁律

1. **全 UTF-8**：MSVC 必须 `/utf-8`；所有字符串传 UTF-8 `std::string` / `const char*`。
2. **仅 UI 线程操作控件（配 `AliveToken` 防悬空）**：后台 `std::thread` 必须用 `laz::Runtime::runOnUI([&]{ ... });`（同步等待）或 `laz::Runtime::postToUI(tok, [=]{ ... });`（非阻塞异步投递，通过 `auto tok = form.aliveToken();` 自动在目标窗体/控件销毁后安全跳过回调，避免悬空句柄崩溃）。
3. **所有权模型**：
   - `parent.add<Widget>(...)` 创建的子控件由 LCL `Owner` 树管理，**轻量句柄可拷贝，严禁手动释放**；
   - 独立对象用 `laz::Form::createStandalone()`（返回 `laz::Owned<Form>`）或 `laz::StringList`（RAII）。
4. **布局优先用自适应，少算像素**：
   - 主框架用 `align(LAZ_AL_TOP / BOTTOM / LEFT / RIGHT / CLIENT)` + `Splitter` + `margin(px)` + `padding(px)`；
   - 设置表单用 `laz::FormLayout`（两列自动对齐）；顺序排布用 `laz::VBox` / `laz::HBox`。
5. **超复杂界面优先人机共编纯文本 `.lfm`**：`lazcpp` 运行库原生直载 `.lfm`（无需预转二进制流，自动忽略 Lazarus IDE 设计期事件占位符）；改完 `.lfm` 直接运行 `pwsh -NoProfile -File scripts\lfm-inspect.ps1 <file.lfm> build\lfm-inspect`（Windows）或 `bash scripts/lfm-inspect.sh <file.lfm> build/lfm-inspect`（Linux/macOS）零重编自动体检与逐页截图！需要强类型绑定、内嵌防检索或构建期变换时用 `lazcpp_add_lfm(...)` / `scripts/lfm2hpp.py`（见 [doc/LFM内嵌与绑定.md](LFM内嵌与绑定.md)）。

## 3. 核心运行时与通用 RTTI（`namespace laz`）

```cpp
// 运行时、异常隔离与跨线程调度
laz::Runtime rt;                                  // sdk_import / sdk_static / sdk_embedded 可无参；动态模式传 dllPath
rt.abiVersion(); rt.versionString();
rt.lastErrorCode(); rt.lastErrorMessage(); rt.clearError();
laz::Runtime::setExceptionHandler([](const std::exception&){});
laz::Runtime::setErrorHandler([](int32_t code, const std::string& msg){}); // 可选 RTTI/方法失败钩子（或定义 LAZCPP_STRICT_RTTI）
laz::Runtime::isUIThread();
auto v = laz::Runtime::runOnUI([&]{ return 42; }); // 同步切回 UI 线程（支持 void 与任意返回值）
laz::Runtime::postToUI([=]{ /* 非阻塞异步投递 */ }); // 底层 Application.QueueAsyncCall，零阻塞防死锁
auto tok = form.aliveToken();                      // 线程安全存活令牌，组件销毁时同步置 false
laz::Runtime::postToUI(tok, [=]{ /* 安全投递：窗体销毁自动跳过 */ });
laz::Runtime::activeCallbackCount();               // 活跃事件回调计数，用于检漏（全事件重入自改绑/自毁安全）
laz::colorRgb(r, g, b);                            // RGB 转 LCL BGR 颜色值

// 应用单例
auto app = laz::Application::instance();
app.title("Title").initialize();
auto form = app.createForm();
app.run(); app.terminate(); app.processMessages();
laz::Application::showMessage("msg");
laz::Application::messageDlg("msg", LAZ_MT_INFORMATION, LAZ_MB_OK | LAZ_MB_CANCEL);
bool dark = laz::Application::isSystemDarkMode();  // 检测 Windows / macOS / Linux 系统暗黑偏好

// 任意 published 属性通用 RTTI（支持点号路径！适用于全部 LCL 类）
w.hasProp("Font.Size");
w.setInt("Font.Size", 11);               w.getInt("Left");
w.setBool("ReadOnly", true);             w.getBool("Checked");
w.setFloat("Value", 2.5);                w.getFloat("Value");
w.setStr("Align", "alClient");           w.getStr("Caption");
w.setStr("Font.Style", "[fsBold]");      w.setInt("BorderSpacing.Around", 6);
w.setObj("Menu", mainMenu.raw());        w.getObj("Canvas");
w.onEvent("OnClick", [](){});            w.clearEvent("OnClick");

// 创建任意未单独封装的已注册 LCL 类（或 #include "lazcpp_widgets.hpp" 使用强类型 laz::widgets::*）
auto cb = laz::Widget::createByClass("TColorBox", form.raw(), panel.raw());

// #include "lazcpp_widgets.hpp" 提供全部已注册 LCL 类的强类型自动补全：
// 1. 真强类型 enum class（laz::enums::*，与 .lfm 枚举名 1:1 一致）：shp.shape(laz::enums::TShapeType::stRoundRect);
// 2. 子对象代理：btn.font().size(11).bold(true);  panel.borderSpacing().around(8);  clb.items().add("Flag");
// 3. 声明式 public 方法（spec/methods.json 自动合并）：grid.autoSizeColumns();  ed.selectAll();
// 4. 运行时也可调用 rt.exportRttiJson() 获取当前 DLL 权威类/属性/枚举清单 JSON。
```

## 4. 控件基类公共方法（均支持链式调用）

- **ComponentBase**：`raw()`, `valid()`, `aliveToken()`, `className()`, `inheritsFrom("TWinControl")`, `name(s)`, `tag(v)`, `find<Widget>(name)`, `hasProp/getInt/setInt/getBool/setBool/getFloat/setFloat/getStr/setStr/getObj/setObj`, `callMethodVoid/Int/Bool/Float/Str/Obj`, `onEvent`/`clearEvent`
- **ControlBase**：`parent(p)`, `left/top/width/height(v)`, `bounds(x,y,w,h)`, `align(LazAlign | str)`, `anchors("[akLeft,akTop,akRight]")`, `margin(all)` / `margin(l,t,r,b)`, `caption(s)`, `enabled(b)`, `visible(b)`, `hint(s)`, `showHint(b)`, `color(c)`, `fontSize(pt)`, `fontColor(c)`, `fontBold(b)`, `font()` (`FontProxy`), `borderSpacing()` (`BorderSpacingProxy`), `show()`, `hide()`, `invalidate()`, `repaint()`, `bringToFront()`, `sendToBack()`, `onClick(void() / void(LazHandle) / nullptr)`, `onDblClick`, `onMouseDown/onMouseUp/onMouseMove`, `onMouseWheel(delta, shift, x, y, handled)`
- **WinControlBase**：`hwnd()`, `focus()`, `focused()`, `doubleBuffered(b)`, `controlCount()`, `padding(all)` / `padding(lr,tb)`, `gridLayout(cols, hGap, vGap)`, `childSizing()` (`ChildSizingProxy`), `onKeyDown/onKeyUp`, `add<ChildWidget>(args...)`

## 5. 全部 `laz::` 控件精准速查

| 类 | 创建 / `parent.add<T>(...)` | 特有方法与事件 |
|---|---|---|
| `Form` | `app.createForm()` / `Form::createStandalone()` | `clientSize(w,h)`, `clientWidth/Height()`, `center()`, `borderStyle("bsDialog")`, `menu(h)`, `allowDropFiles(b)`, `darkTitleBar(b)`, `applyDarkTheme(b)`（Windows/macOS/Linux 跨平台暗黑主题）, `showModal()`, `close()`, `loadFromFile(lfmPath)`, `loadFromMemory(p,n)`, `onShow`/`onResize`/`onClose`/`onCloseQuery`/`onDropFiles` |
| `Panel` | `add<Panel>(cap="")` | `bevelOuter("bvNone"/"bvLowered"/"bvRaised")` |
| `GroupBox` / `ScrollBox` | `add<GroupBox>(cap="")` / `add<ScrollBox>()` | 通用容器，支持 `align`/`padding`/`gridLayout` |
| `Splitter` | `add<Splitter>(LAZ_AL_LEFT).left(w+1).width(5)` | `alLeft` 需将 `left()` 设在左侧面板右边界之后 |
| `PageControl` / `TabSheet` | `add<PageControl>()` -> `pc.addTab("标题")` | `pageCount()`, `activePageIndex(i)`, `onChange` |
| `Label` | `add<Label>(cap="")` | `autoSize(b)`, `wordWrap(b)` |
| `Button` / `BitBtn` | `add<Button>(cap="")` / `add<BitBtn>(cap="")` | `defaultButton(b)`, `cancelButton(b)`, `modalResult(LAZ_MR_OK)`, `click()` |
| `Edit` | `add<Edit>(text="")` | `text(s)`, `textHint(s)`, `readOnly(b)`, `clear()`, `onChange` |
| `Memo` | `add<Memo>(text="")` | `lines()`, `text(s)`, `append(s)`, `clear()`, `readOnly(b)`, `scrollBars("ssAutoVertical")`, `onChange` |
| `SpinEdit` / `FloatSpinEdit` | `add<SpinEdit>(0)` / `add<FloatSpinEdit>(0.0)` | `range(min,max)`, `value(v)`, `increment(step)`, `onChange` |
| `DateTimePicker` | `add<DateTimePicker>()` | `kind("dtkDate"/"dtkTime"/"dtkDateTime")`, `unixTime(sec)`, `onChange` |
| `CheckBox` | `add<CheckBox>(cap="")` | `checked(b)`, `onChange` |
| `RadioGroup` | `add<RadioGroup>(cap="")` | `items()`, `itemIndex(i)` |
| `ComboBox` / `ListBox` | `add<ComboBox>()` / `add<ListBox>()` | `items()`, `addItem(s)`, `style("csDropDownList")`, `itemIndex(i)`, `text(s)`, `onChange` |
| `ProgressBar` / `TrackBar` | `add<ProgressBar>()` / `add<TrackBar>()` | `range(min,max)`, `position(v)`, `onChange`(TrackBar) |
| `Timer` | `Timer::create(owner, ms=1000, start=false)` | `interval(ms)`, `enabled(b)`, `onTimer` |
| `MainMenu` / `MenuItem` | `MainMenu::create(owner)` | `addTopMenu(s)` -> `addSubItem(s, fn)`, `shortCut("Ctrl+S")`, `onClick` |
| `ToolBar` / `ToolButton` | `add<ToolBar>()` | `showCaptions(b)`, `flat(b)`, `buttonSize(w,h)`, `addButton(s, fn)`, `addSeparator()` |
| `StatusBar` | `add<StatusBar>()` | `simplePanel(b)`, `simpleText(s)`, `addPanel(text, width)`（自动关 SimplePanel） |
| `StringGrid` | `add<StringGrid>(cols, rows)` | `colCount/rowCount`, `fixedCols/fixedRows`, `cell(c,r,s)`, `colWidth/rowHeight`, `clear()`, `onSelectCell`, `onDrawCell(cv, c, r, l, t, r, b, state)` |
| `ValueListEditor` | `add<ValueListEditor>()` | `setValue(k,v)`, `value(k)`, `colWidth(c,px)` |
| `TreeView` / `TreeNode` | `add<TreeView>()` | `addRoot(s)`, `addChild(n,s)`, `count()`, `clear()`, `selected()`, `fullExpand/Collapse()`, `onChange` |
| `ListView` / `ListItem` | `add<ListView>()` | `viewStyle("vsReport")`, `rowSelect(b)`, `gridLines(b)`, `ownerData(b)`, `itemCount(n)`, `addColumn(s,w)`, `addItem(s, subs)`, `count()`, `clear()`, `onSelectItem`, `onData(item, idx)`（压测覆盖 50 万行虚拟列表） |
| `Image` / `PaintBox` / `Canvas` | `add<Image>()` / `add<PaintBox>()` | `Image`: `loadFromFile(p)`, `stretch(b)`, `proportional(b)`；`PaintBox`: `canvas()`, `onPaint`；`Canvas`: `pen`, `brush`, `font`, `moveTo`, `lineTo`, `rectangle`, `ellipse`, `textOut`, `polyline(xyPairs)`, `polygon(xyPairs)`, `blitRgba(x, y, w, h, rgba, stride)` |
| `Strings` / `StringList` / `Clipboard` | `StringList` / `Clipboard::text()` | `count()`, `at(i)`, `set(i,s)`, `add(s)`, `insert(i,s)`, `removeAt(i)`, `clear()`, `indexOf(s)`, `text()`, `toVector()` |

## 6. 布局辅助器速查

```cpp
// 两列表单（推荐用于设置弹窗）
laz::FormLayout fl(panel, /*x*/16, /*y*/16, /*labelW*/100, /*fieldW*/260, /*rowH*/26, /*rowGap*/10);
auto edHost = fl.addRow<laz::Edit>("Host:", "127.0.0.1");
auto spPort = fl.addRow<laz::SpinEdit>("Port:", 8080);

// 垂直 / 水平顺序排布
laz::VBox col(16, 16, 400, 8);
col.place(memo, 160);
auto row = col.row(30, 10);
row.place(btnOk, 100);
row.place(btnCancel, 100);
```

## 7. 纯文本 `.lfm` 编写规范（5 条防踩坑要点）

1. **只用已注册的 LCL 类**（默认 `lcl-all` 含 103 内置 + 1 插件 = 104 类、`full` 含 119 内置 / 120 含插件，详见 [doc/选型与迁移.md](选型与迁移.md)），禁止虚构 `TRichEdit`/`TWebBrowser` 等未注册类。
2. **`TSplitter` 初始边界顺序**：`alLeft` 的 `Left` 必须大于左侧面板右边界；`alRight` 的 `Left` 必须小于右侧面板 `Left`；`alBottom` 的 `Top` 必须小于底部面板 `Top`。
3. **字符串与 `&` 转义**：字符串用单引号 `'...'`，内部单引号写 `''`；标题要显示字面 `&` 必须写 `&&`（如 `'Alarms && Events'`）。
4. **常用集合语法**：嵌套属性用点号（`BorderSpacing.Around = 6`、`ChildSizing.ControlsPerLine = 4`），集合用方括号（`Font.Style = [fsBold]`），列表用圆括号（`Items.Strings = ('A' 'B')`），状态栏分栏用尖括号且 `SimplePanel = False`（`Panels = < item Text = 'Ready' Width = 200 end >`）。
5. **命名与事件解耦**：需在 C++ 绑定的控件均设唯一 `Name`；新加控件无需写 `OnClick = ...`（人用 Lazarus 拖出残留的占位符也会自动忽略）。

## 8. AI 视觉验收闭环

```cpp
#include "lazcpp_inspect.hpp"

form.show();
app.processMessages();
auto report = laz::inspect::checkLayout(form);
std::printf("%s", report.toText().c_str());      // 重叠 / 越界 / 零尺寸报告
laz::inspect::capturePng(form, "preview.png");   // 零额外库依赖，输出标准 PNG
```

修改任意 `.lfm` 后直接零重编体检与逐页截图：

```powershell
# Windows
pwsh -NoProfile -File scripts\lfm-inspect.ps1 examples\scada-studio\forms\ScadaStudio.lfm build\lfm-inspect
```

```bash
# Linux / macOS
bash scripts/lfm-inspect.sh examples/scada-studio/forms/ScadaStudio.lfm build/lfm-inspect
```
