**English** | [简体中文](../AI_GUIDE.md)

# lazcpp C++17 & LFM Quick Reference (AI & Developer Cheat Sheet)

> Designed for C++17 developers and AI Coding Agents building native Windows (Win64 / Win32), Linux (`x86_64`/`ARM64` Qt6 / Qt5 / GTK3 / GTK2), and macOS (`arm64`/`x64` Cocoa) desktop UIs. Every API listed below is verified against the codebase — do not invent unlisted method names.

## 1. 4-Core-Directive CMake Integration

Build the SDK once (`.\build.bat -Arch all` on Windows — add `-Static` for `sdk_static`; `bash scripts/build-linux.sh --ws qt6|qt5|gtk3|gtk2 [--static]` on Linux; `bash scripts/build-macos.sh [--static]` on macOS) to generate `build/sdk/`, then integrate into any C++17 project (automatically configures `/utf-8`, PerMonitorV2 HiDPI + ComCtl32 v6 manifest, RPATH, and binary deployment):

```cmake
cmake_minimum_required(VERSION 3.15)
project(myapp LANGUAGES CXX)
find_package(lazcpp CONFIG REQUIRED)              # -DCMAKE_PREFIX_PATH=<repo>/build/sdk
add_executable(myapp main.cpp)                    # add WIN32 + /ENTRY:mainCRTStartup (MSVC) or -mwindows (MinGW) to hide console
target_link_libraries(myapp PRIVATE lazcpp::sdk_import) # or lazcpp::sdk / lazcpp::sdk_static / lazcpp::sdk_embedded
lazcpp_configure_app(myapp)
```

> With **`lazcpp::sdk_static`**, `lazcpp_static.lib` / `liblazcpp_static.a` is linked directly into your binary (**zero sidecar library, zero runtime extraction**, with optional widget groups lazily registered & dead-stripped when unused — best for strict antivirus & macOS Hardened Runtime; call `lazcpp_enable_static_eager_all(myapp)` if loading arbitrary un-scanned `.lfm` files). With **`lazcpp::sdk_embedded`**, `lazcpp_configure_app` skips copying `lazcpp.dll`/`liblazcpp.so` and produces a **standalone single-file executable** (~1.7–2.0 MB on Windows with `/MT` or `/MD`; ~2.7 MB on Linux Qt5 with bundled `libQt5Pas.so.1` loaded via `memfd_create` in memory, falling back to disk cache if restricted; overridable via `LAZCPP_EMBED_MODE=disk` and `LAZCPP_EMBED_CACHE_DIR`).

## 2. Five Golden Rules

1. **UTF-8 Everywhere**: MSVC must use `/utf-8` (auto-added by CMake); pass UTF-8 `std::string` / `const char*` to all APIs.
2. **UI Thread Only (Use `AliveToken` for Async Safety)**: Worker `std::thread`s must marshal UI calls via `laz::Runtime::runOnUI([&]{ ... })` (synchronous) or `laz::Runtime::postToUI(tok, [=]{ ... })` (non-blocking async, where `auto tok = form.aliveToken();` automatically skips execution if the form/widget was destroyed).
3. **Ownership Model**:
   - Child controls from `parent.add<Widget>(...)` are owned by the LCL `Owner` tree — lightweight copyable handles, **never call `laz_free` manually**.
   - Standalone top-level objects use RAII `laz::Form::createStandalone()` (`laz::Owned<Form>`) or `laz::StringList`.
4. **Prefer Adaptive Layouts Over Hardcoded Pixels**:
   - App shells: `align(LAZ_AL_TOP / BOTTOM / LEFT / RIGHT / CLIENT)` + `Splitter` + `margin(px)` + `padding(px)`;
   - Settings dialogs: `laz::FormLayout` (two-column aligned); sequential groups: `laz::VBox` / `laz::HBox`.
5. **Use Pure-Text `.lfm` for Complex UIs**: `lazcpp` loads pure-text `.lfm` natively (auto-ignoring Lazarus IDE design-time event stubs). After editing `.lfm`, run `pwsh -NoProfile -File scripts\lfm-inspect.ps1 <file.lfm> build\lfm-inspect` (Windows) or `bash scripts/lfm-inspect.sh <file.lfm> build/lfm-inspect` (Linux/macOS) for zero-recompile layout auditing and per-tab PNG captures. Use `lazcpp_add_lfm(...)` / `scripts/lfm2hpp.py` for typed binding, embedding, and wrapper hooks (see [lfm-embedding.md](lfm-embedding.md)).

## 3. Runtime, Thread Dispatch & Universal RTTI (`namespace laz`)

```cpp
// Runtime, exception barrier & cross-thread dispatch
laz::Runtime rt;                                  // Default nullptr for sdk_import / sdk_static / sdk_embedded; pass dllPath for dynamic
rt.abiVersion(); rt.versionString();
rt.lastErrorCode(); rt.lastErrorMessage(); rt.clearError();
laz::Runtime::setExceptionHandler([](const std::exception&){});
laz::Runtime::setErrorHandler([](int32_t code, const std::string& msg){}); // Optional RTTI/method failure hook (or define LAZCPP_STRICT_RTTI)
laz::Runtime::isUIThread();
auto v = laz::Runtime::runOnUI([&]{ return 42; });           // Sync marshal to UI thread
laz::Runtime::postToUI([=]{ /* non-blocking async */ });     // Thread-safe QueueAsyncCall
auto tok = form.aliveToken();                                // Thread-safe destroy watcher
laz::Runtime::postToUI(tok, [=]{ /* skipped if closed */ }); // Dangling-handle-safe async post
laz::Runtime::activeCallbackCount();                         // Leak-check counter (all events re-entrant safe)
laz::colorRgb(r, g, b);                                      // RGB -> LCL BGR color

// Application singleton
auto app = laz::Application::instance();
app.title("Title").initialize();
auto form = app.createForm();
app.run(); app.terminate(); app.processMessages();
laz::Application::showMessage("msg");
laz::Application::messageDlg("msg", LAZ_MT_INFORMATION, LAZ_MB_OK | LAZ_MB_CANCEL);
bool dark = laz::Application::isSystemDarkMode();            // Detects Windows / macOS / Linux dark mode

// Universal RTTI for ANY published property (dotted paths supported across all LCL classes)
w.hasProp("Font.Size");
w.setInt("Font.Size", 11);               w.getInt("Left");
w.setBool("ReadOnly", true);             w.getBool("Checked");
w.setFloat("Value", 2.5);                w.getFloat("Value");
w.setStr("Align", "alClient");           w.getStr("Caption");
w.setStr("Font.Style", "[fsBold]");      w.setInt("BorderSpacing.Around", 6);
w.setObj("Menu", mainMenu.raw());        w.getObj("Canvas");
w.onEvent("OnClick", [](){});            w.clearEvent("OnClick");

// Instantiate any registered LCL class dynamically, or #include "lazcpp_widgets.hpp" for full typed classes:
auto cb = laz::Widget::createByClass("TColorBox", form.raw(), panel.raw());

// With #include "lazcpp_widgets.hpp":
// 1. Strongly-typed enums: shp.shape(laz::enums::TShapeType::stRoundRect);
// 2. Sub-object proxies:   btn.font().size(11).bold(true); panel.borderSpacing().around(8); clb.items().add("Flag");
// 3. Declarative methods:  grid.autoSizeColumns(); ed.selectAll();
// 4. Runtime catalog JSON: rt.exportRttiJson() returns authoritative classes/properties/enums metadata.
```

## 4. Base Mixin Methods (All Chainable)

- **ComponentBase**: `raw()`, `valid()`, `aliveToken()`, `className()`, `inheritsFrom("TWinControl")`, `name(s)`, `tag(v)`, `find<Widget>(name)`, `hasProp/getInt/setInt/getBool/setBool/getFloat/setFloat/getStr/setStr/getObj/setObj`, `callMethodVoid/Int/Bool/Float/Str/Obj`, `onEvent`/`clearEvent`
- **ControlBase**: `parent(p)`, `left/top/width/height(v)`, `bounds(x,y,w,h)`, `align(LazAlign | str)`, `anchors("[akLeft,akTop,akRight]")`, `margin(all)` / `margin(l,t,r,b)`, `caption(s)`, `enabled(b)`, `visible(b)`, `hint(s)`, `showHint(b)`, `color(c)`, `fontSize(pt)`, `fontColor(c)`, `fontBold(b)`, `font()` (`FontProxy`), `borderSpacing()` (`BorderSpacingProxy`), `show()`, `hide()`, `invalidate()`, `repaint()`, `bringToFront()`, `sendToBack()`, `onClick(void() / void(LazHandle) / nullptr)`, `onDblClick`, `onMouseDown/onMouseUp/onMouseMove`, `onMouseWheel(delta, shift, x, y, handled)`
- **WinControlBase**: `hwnd()`, `focus()`, `focused()`, `doubleBuffered(b)`, `controlCount()`, `padding(all)` / `padding(lr,tb)`, `gridLayout(cols, hGap, vGap)`, `childSizing()` (`ChildSizingProxy`), `onKeyDown/onKeyUp`, `add<ChildWidget>(args...)`

## 5. Core `laz::` Widget Reference

| Class | Creation / `parent.add<T>(...)` | Specific Methods & Events |
|---|---|---|
| `Form` | `app.createForm()` / `Form::createStandalone()` | `clientSize(w,h)`, `clientWidth/Height()`, `center()`, `borderStyle("bsDialog")`, `menu(h)`, `allowDropFiles(b)`, `darkTitleBar(b)`, `applyDarkTheme(b)` (cross-platform Windows/macOS/Linux dark theme), `showModal()`, `close()`, `loadFromFile(lfmPath)`, `loadFromMemory(p,n)`, `onShow`/`onResize`/`onClose`/`onCloseQuery`/`onDropFiles` |
| `Panel` | `add<Panel>(cap="")` | `bevelOuter("bvNone"/"bvLowered"/"bvRaised")` |
| `GroupBox` / `ScrollBox` | `add<GroupBox>(cap="")` / `add<ScrollBox>()` | General containers supporting `align`/`padding`/`gridLayout` |
| `Splitter` | `add<Splitter>(LAZ_AL_LEFT).left(w+1).width(5)` | For `alLeft`, place `left()` past the left panel's right edge |
| `PageControl` / `TabSheet` | `add<PageControl>()` -> `pc.addTab("Title")` | `pageCount()`, `activePageIndex(i)`, `onChange` |
| `Label` | `add<Label>(cap="")` | `autoSize(b)`, `wordWrap(b)` |
| `Button` / `BitBtn` | `add<Button>(cap="")` / `add<BitBtn>(cap="")` | `defaultButton(b)`, `cancelButton(b)`, `modalResult(LAZ_MR_OK)`, `click()` |
| `Edit` | `add<Edit>(text="")` | `text(s)`, `textHint(s)`, `readOnly(b)`, `clear()`, `onChange` |
| `Memo` | `add<Memo>(text="")` | `lines()`, `text(s)`, `append(s)`, `clear()`, `readOnly(b)`, `scrollBars("ssAutoVertical")`, `onChange` |
| `SpinEdit` / `FloatSpinEdit` | `add<SpinEdit>(0)` / `add<FloatSpinEdit>(0.0)` | `range(min,max)`, `value(v)`, `increment(step)`, `onChange` |
| `DateTimePicker` | `add<DateTimePicker>()` | `kind("dtkDate"/"dtkTime"/"dtkDateTime")`, `unixTime(sec)`, `onChange` |
| `CheckBox` | `add<CheckBox>(cap="")` | `checked(b)`, `onChange` |
| `RadioGroup` | `add<RadioGroup>(cap="")` | `items()`, `itemIndex(i)` |
| `ComboBox` / `ListBox` | `add<ComboBox>()` / `add<ListBox>()` | `items()`, `addItem(s)`, `style("csDropDownList")`, `itemIndex(i)`, `text(s)`, `onChange` |
| `ProgressBar` / `TrackBar` | `add<ProgressBar>()` / `add<TrackBar>()` | `range(min,max)`, `position(v)`, `onChange` (`TrackBar`) |
| `Timer` | `Timer::create(owner, ms=1000, start=false)` | `interval(ms)`, `enabled(b)`, `onTimer` |
| `MainMenu` / `MenuItem` | `MainMenu::create(owner)` | `addTopMenu(s)` -> `addSubItem(s, fn)`, `shortCut("Ctrl+S")`, `onClick` |
| `ToolBar` / `ToolButton` | `add<ToolBar>()` | `showCaptions(b)`, `flat(b)`, `buttonSize(w,h)`, `addButton(s, fn)`, `addSeparator()` |
| `StatusBar` | `add<StatusBar>()` | `simplePanel(b)`, `simpleText(s)`, `addPanel(text, width)` (auto-disables `SimplePanel`) |
| `StringGrid` | `add<StringGrid>(cols, rows)` | `colCount/rowCount`, `fixedCols/fixedRows`, `cell(c,r,s)`, `colWidth/rowHeight`, `clear()`, `onSelectCell`, `onDrawCell(cv, c, r, l, t, r, b, state)` |
| `ValueListEditor` | `add<ValueListEditor>()` | `setValue(k,v)`, `value(k)`, `colWidth(c,px)` |
| `TreeView` / `TreeNode` | `add<TreeView>()` | `addRoot(s)`, `addChild(n,s)`, `count()`, `clear()`, `selected()`, `fullExpand/Collapse()`, `onChange` |
| `ListView` / `ListItem` | `add<ListView>()` | `viewStyle("vsReport")`, `rowSelect(b)`, `gridLines(b)`, `ownerData(b)`, `itemCount(n)`, `addColumn(s,w)`, `addItem(s, subs)`, `count()`, `clear()`, `onSelectItem`, `onData(item, idx)` (tested up to 500k virtual rows) |
| `Image` / `PaintBox` / `Canvas` | `add<Image>()` / `add<PaintBox>()` | `Image`: `loadFromFile(p)`, `stretch(b)`, `proportional(b)`; `PaintBox`: `canvas()`, `onPaint`; `Canvas`: `pen`, `brush`, `font`, `moveTo`, `lineTo`, `rectangle`, `ellipse`, `textOut`, `polyline(xyPairs)`, `polygon(xyPairs)`, `blitRgba(x, y, w, h, rgba, stride)` |
| `Strings` / `StringList` / `Clipboard` | `StringList` / `Clipboard::text()` | `count()`, `at(i)`, `set(i,s)`, `add(s)`, `insert(i,s)`, `removeAt(i)`, `clear()`, `indexOf(s)`, `text()`, `toVector()` |

## 6. Layout Helpers

```cpp
// Two-column aligned form (ideal for settings dialogs)
laz::FormLayout fl(panel, /*x*/16, /*y*/16, /*labelW*/100, /*fieldW*/260, /*rowH*/26, /*rowGap*/10);
auto edHost = fl.addRow<laz::Edit>("Host:", "127.0.0.1");
auto spPort = fl.addRow<laz::SpinEdit>("Port:", 8080);

// Vertical / horizontal sequential layout
laz::VBox col(16, 16, 400, 8);
col.place(memo, 160);
auto row = col.row(30, 10);
row.place(btnOk, 100);
row.place(btnCancel, 100);
```

## 7. Pure-Text `.lfm` Authoring Rules (5 Essentials)

1. **Use only registered LCL classes** (`lcl-all` default has 103 built-in + 1 plugin = 104 classes; `full` has 119 built-in / 120 incl. plugin; see [evaluation-and-migration.md](evaluation-and-migration.md)); do not invent unregistered classes such as `TRichEdit`/`TWebBrowser`.
2. **`TSplitter` initial order**: `alLeft` splitter `Left` must be `>` left panel's right edge; `alRight` `Left` `<` right panel `Left`; `alBottom` `Top` `<` bottom panel `Top`.
3. **Strings & `&` escaping**: single quotes `'...'` (escape literal quote as `''`); literal `&` in captions must be `&&` (`'Alarms && Events'`).
4. **Property syntax**: dotted paths (`BorderSpacing.Around = 6`, `ChildSizing.ControlsPerLine = 4`), sets in brackets (`Font.Style = [fsBold]`), string lists in parentheses (`Items.Strings = ('A' 'B')`), status bar panels in angle brackets with `SimplePanel = False` (`Panels = < item Text = 'Ready' Width = 200 end >`).
5. **Decoupled names & events**: give every C++-bound control a unique `Name`; omit `OnClick = ...` (any IDE stubs are auto-ignored).

## 8. Automated Visual Self-Check Loop

```cpp
#include "lazcpp_inspect.hpp"

form.show();
app.processMessages();
auto report = laz::inspect::checkLayout(form);
std::printf("%s", report.toText().c_str());      // overlap / overflow / zero-size report
laz::inspect::capturePng(form, "preview.png");   // zero-dependency PNG output
```

Zero-recompile `.lfm` audit + per-tab screenshot command:

```powershell
# Windows
pwsh -NoProfile -File scripts\lfm-inspect.ps1 examples\scada-studio\forms\ScadaStudio.lfm build\lfm-inspect
```

```bash
# Linux / macOS
bash scripts/lfm-inspect.sh examples/scada-studio/forms/ScadaStudio.lfm build/lfm-inspect
```
