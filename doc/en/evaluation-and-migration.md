**English** | [简体中文](../选型与迁移.md)

# Evaluation, Widget Catalog & Qt Migration Guide

> This guide helps C/C++ developers and architects evaluate `lazcpp` for **Windows (Win64 / Win32, MSVC & MinGW-w64)**, **Linux (`x86_64` & `ARM64`, Qt6 / Qt5 / GTK2 + `openEuler 24.03 LTS`)**, and **macOS (`ARM64` Apple Silicon & `x86_64` Intel, native Cocoa)** desktop applications, covering:
> 1. Objective positioning, strengths, and honest limitations;
> 2. Side-by-side comparison with Qt 6 / wxWidgets / Dear ImGui / FLTK / WinUI 3;
> 3. Complete catalog of all **119 built-in LCL classes** + **`3rd-party/` plugin system**;
> 4. Widget-by-widget mapping table (**Qt Widgets ↔ `lazcpp` ↔ wxWidgets**);
> 5. **Qt → `lazcpp` migration decision guide**, hybrid architecture, and code equivalents;
> 6. Recommended open-source Lazarus/LCL libraries to drop into `3rd-party/`.

---

## 1. Objective Positioning & Trade-Offs

The underlying **Lazarus + Free Pascal LCL** stack has been battle-tested for 25+ years across production tools (Cheat Engine, Double Commander, PeaZip, CudaText, and industrial SCADA/instrument apps). `lazcpp` bridges LCL cleanly to modern C++17 via **140 frozen C ABI v1 exports**, universal `TypInfo` RTTI reflection, declarative method dispatch, re-entrant-safe zero-leak event slots, `AliveToken` async dispatch, and single-binary `sdk_embedded` packaging — verified across **9 public GitHub Actions CI jobs** (**Windows Win64/Win32 MSVC & MinGW-w64**, **Linux `x86_64` & `ARM64` Qt6 / low-glibc Qt5 / GTK2 + `openEuler 24.03 LTS`**, and **macOS 15 `ARM64` & `x86_64` Cocoa**) with deterministic 1,000-cycle / 16-thread / 500k-row stress and leak gates.

### Where `lazcpp` Excels
- **Zero-friction C++ integration**: C++ consumers never install Lazarus or FPC; 4 lines of CMake handle UTF-8, HiDPI manifests, linking, and single-file embedding.
- **Three seamless linking modes**: Dynamic load (`lazcpp::sdk`), import-lib / direct link (`lazcpp::sdk_import`), and **single-file static embedded (`lazcpp::sdk_embedded`)** producing ~1.7–2.0 MB Windows `/MT` zero-dependency EXEs or ~2.7 MB Linux Qt5 standalone binaries (`memfd_create` in-memory + bundled `libQt5Pas.so.1`).
- **Compiler-agnostic ABI**: Frozen 140-export C ABI works across MSVC 2019–2026 (`/MT` & `/MD`), Clang, MinGW, and GCC.
- **Ultra-lightweight deployment with 3-tier pruning**: `3.09–4.74 MB` DLL on Win64 (`3.48 MB` Win32, `1.57 MB` embedded `.lib`), `4.13–6.90 MB` `.so` on Linux x64 Qt5/Qt6 (`2.44–2.54 MB` embedded `.a`), `3.45–5.16 MB` `.dylib` on macOS Cocoa (`1.48–1.59 MB` `.a`), or `full` (`7.11 MB` Win64 / `9.80 MB` Linux Qt5 with `SynEdit` + `TAChart` + `Printers`).
- **Dual-mode authoring**: Write pure C++17 code (`FormLayout`/`VBox`/`HBox`/`align`) for small tools, or co-author pure-text `.lfm` layouts (humans in Lazarus IDE + AI directly editing `.lfm` with zero-recompile visual inspection).
- **Zero-glue `3rd-party/` plugins**: Drop any third-party Pascal LCL component into `3rd-party/<name>/` with a 10-line `lazcpp_plugin.json` to get automatic `.lfm` loading, RTTI access, strongly-typed `enum class`, and C++17 headers.
- **Native `HWND` / X11 interop**: `widget.hwnd()` embeds Edge WebView2, DirectX, OpenGL, Vulkan, or FFmpeg viewports directly inside any `Panel`.
- **Commercial-friendly license**: Lazarus **modified LGPL** permits closed-source commercial software.

### Honest Limitations & Production Boundaries
1. **Classic native aesthetic**: Uses native Win32 / Qt6 / Qt5 / GTK2 / Cocoa controls — no built-in QSS/CSS stylesheet engine, rounded drop shadows, or GPU transition animations. For modern dashboards, either embed Edge WebView2 in a `Panel::hwnd()` or add `BGRAControls` via `3rd-party/`.
2. **Platform coverage**: Production-verified across **all 3 desktop OSes and 9 public CI jobs** — **Windows (Win64 / Win32, MSVC & MinGW-w64)**, **Linux (`x86_64` & `ARM64`, Qt6 / low-glibc Qt5 / GTK2 + `openEuler 24.03 LTS`)** under X11/XWayland, and **macOS 15 (`ARM64` Apple Silicon & `x86_64` Intel, native Cocoa)**. **Linux GTK3** remains experimental due to upstream Lazarus 4.4 beta limitations; pure-native Wayland (without XWayland) has not yet been verified in headless CI.
3. **Verification scope**: [tests/test_stress.cpp](../../tests/test_stress.cpp) enforces deterministic gates for re-entrancy UAF, 16-thread 8,000-post destroy races, 1,000-cycle zero GDI/USER/FD/RSS/Callback leaks, 200-frame 2D FPS, 500k virtual lists, and malformed `.lfm` / 2 MB UTF-8 fuzzing. Multi-day real-user desktop soak, hot-plug mixed-DPI monitors, and complex CJK IME edge cases should still be included in your application's final QA.
4. **Rare non-published methods**: All `published` properties & `TNotifyEvent` events work automatically; obscure non-published `public` methods can be inspected via `scripts/scan-lcl-methods.ps1 -ClassName T...` and added in 1 JSON entry in [spec/methods.json](../../spec/methods.json) (`< 1s` incremental rebuild).

---

## 2. Comparison With Mainstream C++ GUI Frameworks

| Dimension | **lazcpp** | **Qt 6 Widgets** | **wxWidgets** | **Dear ImGui** | **FLTK** | **WinUI 3 (C++/WinRT)** |
|---|---|---|---|---|---|---|
| **Verified Platforms** | **Win64/Win32 (MSVC+MinGW), Linux x64/ARM64 (Qt6/Qt5/GTK2 + openEuler), macOS ARM64/x64 (Cocoa)** | Cross-platform | Cross-platform | Cross-platform (GPU) | Cross-platform | Win10 1809+ / Win11 only |
| **Release Runtime Size** | **3.08–4.74 MB DLL / ~1.7–2.0 MB single EXE (Win64)**<br>**3.48 MB (Win32) / 2.7 MB single binary (Linux Qt5)**<br>**3.45–5.16 MB `.dylib` / 1.48–1.59 MB `.a` (macOS Cocoa)** | 30–45 MB+ (multi-DLL) | 8–12 MB | ~1.5 MB (+ backend) | ~1.2 MB (static) | 50–80+ MB |
| **C++ Setup Simplicity** | **Very High (9.5/10)** | Moderate (5.5/10) | Moderate (6/10) | High (8.5/10) | High (8.5/10) | Low (4.5/10) |
| **C++17 Ergonomics** | **High (8.8/10)** | **Top (9/10)** | Moderate (6.5/10) | Very High (8.8/10) | Dated (5.5/10) | Moderate (6.5/10) |
| **Native Controls / IME / HiDPI** | **Strong (8.8/10)** | **Strong (9/10)** | **Strong (8.5/10)** | Weak (4.5/10) | Weak (5/10) | **Strong (9/10)** |
| **Visual Designer + AI Loop** | **Pure-text `.lfm` direct load + zero-recompile PNG audit** | **Top (Qt Designer `.ui`)** | Moderate (3rd-party) | None | Weak (FLUID) | Good (XAML) |
| **Modern Styling / Animations** | Basic (5.5/10; use WebView2 / `BGRAControls`) | **Strong (8.5/10)** | Basic (5.5/10) | Strong (8.5/10) | Minimal (4/10) | **Top (9.5/10)** |
| **Commercial License** | **modified LGPL (friendly)** | LGPLv3 / Commercial | **wxWindows** | **MIT** | **LGPL + exc.** | **MIT** |

---

## 3. Built-In Widget Catalog (119 Classes + `3rd-party/` Auto-Plugins)

- **`core` (23 classes — `minimal` and up)**: `TForm`, `TFrame`, `TPanel`, `TGroupBox`, `TScrollBox`, `TSplitter`, `TPageControl`, `TTabSheet`, `TPaintBox`, `TImage`, `TButton`, `TLabel`, `TEdit`, `TMemo`, `TCheckBox`, `TRadioButton`, `TListBox`, `TComboBox`, `TMainMenu`, `TPopupMenu`, `TMenuItem`, `TStatusBar`, `TTimer`.
- **`ext` (47 classes — `standard` and up)**: `TFlowPanel`, `THeaderControl`, `TBevel`, `TShape`, `TScrollBar`, `TButtonPanel`, `TPairSplitter`, `TPairSplitterSide`, `TNotebook`, `TPage`, `TControlBar`, `TTabControl`, `TArrow`, `TBitBtn`, `TSpeedButton`, `TColorButton`, `TToggleBox`, `TStaticText`, `TLabeledEdit`, `TMaskEdit`, `TSpinEdit`, `TFloatSpinEdit`, `TDirectoryEdit`, `TFileNameEdit`, `TDateEdit`, `TTimeEdit`, `TCalcEdit`, `TRadioGroup`, `TCheckGroup`, `TCheckListBox`, `TComboBoxEx`, `TCheckComboBox`, `TColorBox`, `TColorListBox`, `TToolBar`, `TToolButton`, `TCoolBar`, `TActionList`, `TAction`, `TProgressBar`, `TTrackBar`, `TUpDown`, `TImageList`, `TTrayIcon`, `TIdleTimer`, `TApplicationProperties`, `TPopupNotifier`.
- **`grids` (5 classes — `standard` and up)**: `TStringGrid` (CSV/sort/`onDrawCell`), `TDrawGrid`, `TValueListEditor`, `TTreeView`, `TListView` (100k+ virtual `OwnerData` + `onData`).
- **`datetime` & `dialogs` (14 classes — `standard` and up)**: `TDateTimePicker`, `TCalendar`, `TOpenDialog`, `TSaveDialog`, `TSelectDirectoryDialog`, `TColorDialog`, `TFontDialog`, `TTaskDialog`, `TOpenPictureDialog`, `TSavePictureDialog`, `TFindDialog`, `TReplaceDialog`, `TCalculatorDialog`, `TCalendarDialog` (all dialogs auto-generate `execute()`).
- **`shell`, `lazctrls`, `storage` (14 classes — `lcl-all` default, 103 built-in)**: `TShellTreeView` (`selectedPath()`), `TShellListView`, `TFileListBox`, `TFilterComboBox`, `TDividerBevel`, `TExtendedNotebook`, `TListFilterEdit`, `TListViewFilterEdit`, `TTreeFilterEdit`, `TCheckBoxThemed`, `TShortPathEdit`, `TIniPropStorage`, `TXMLPropStorage`, `TJSONPropStorage`.
- **`printers`, `synedit`, `tachart` (16 classes — `full` preset, 119 built-in)**: `TPrintDialog`, `TPrinterSetupDialog`, `TPageSetupDialog`, `TSynEdit` (`loadFromFile`/`saveToFile`/`gotoLine`/`clearAll`) + 7 syntax highlighters (`Cpp`/`Pas`/`HTML`/`XML`/`SQL`/`Ini`/`Python`), `TChart` (`addSeries`/`clearSeries`/`zoomFull`) + `TLineSeries`/`TBarSeries`/`TAreaSeries`/`TPieSeries` (`addXY`/`clear`/`count`).
- **Bundled `3rd-party/` plugin**: `TLazLedGauge` in [3rd-party/laz_gauge/](../../3rd-party/laz_gauge/README.md) (see [third-party-controls.md](third-party-controls.md)).

---

## 4. Widget-by-Widget Mapping (Qt Widgets ↔ `lazcpp` ↔ wxWidgets)

| Category | Qt 6 Widgets | **`lazcpp`** | wxWidgets | Notes |
|---|---|---|---|---|
| App & Event Loop | `QApplication` | `laz::Application` | `wxApp` | 1:1 equivalent |
| Top-Level Window / Dialog | `QMainWindow` / `QDialog` | `laz::Form` (`show`/`showModal`) | `wxFrame` / `wxDialog` | Unified `Form` |
| Panel / Group / Scroll | `QWidget` / `QFrame` / `QGroupBox` / `QScrollArea` | `laz::Panel` / `GroupBox` / `ScrollBox` / `widgets::Frame` | `wxPanel` / `wxStaticBox` / `wxScrolledWindow` | 1:1 equivalent |
| Tabs & Splitters | `QTabWidget` / `QSplitter` | `laz::PageControl`+`TabSheet` / `Splitter` / `PairSplitter` | `wxNotebook` / `wxSplitterWindow` | 1:1 equivalent |
| Labels & Buttons | `QLabel` / `QPushButton` / `QToolButton` | `laz::Label` / `Button` / `BitBtn` / `SpeedButton` / `ButtonPanel` | `wxStaticText` / `wxButton` / `wxBitmapButton` | 1:1 equivalent |
| Text / Code Editors | `QLineEdit` / `QPlainTextEdit` | `laz::Edit` / `Memo` / `MaskEdit` / `SynEdit` (`full`) | `wxTextCtrl` / `wxStyledTextCtrl` | Plain text + syntax highlighting |
| Numeric / Date / Path | `QSpinBox` / `QDoubleSpinBox` / `QDateTimeEdit` / `QCalendarWidget` | `laz::SpinEdit` / `FloatSpinEdit` / `DateTimePicker` / `Calendar` / `FileNameEdit` / `CalcEdit` | `wxSpinCtrl` / `wxSpinCtrlDouble` / `wxDatePickerCtrl` | Strongly-typed headers |
| Check / Radio / Color | `QCheckBox` / `QRadioButton` / `QButtonGroup` | `laz::CheckBox` / `RadioButton` / `RadioGroup` / `CheckGroup` / `CheckListBox` / `ColorBox` | `wxCheckBox` / `wxRadioButton` / `wxRadioBox` | Rich built-in groups |
| Combo / List | `QComboBox` / `QListWidget` | `laz::ComboBox` / `ListBox` / `CheckComboBox` / `ComboBoxEx` | `wxComboBox` / `wxListBox` / `wxCheckListBox` | 1:1 equivalent |
| Progress / Slider / Timer | `QProgressBar` / `QSlider` / `QTimer` | `laz::ProgressBar` / `TrackBar` / `Timer` / `IdleTimer` | `wxGauge` / `wxSlider` / `wxTimer` | 1:1 equivalent |
| Menu / Toolbar / Status | `QMenuBar` / `QMenu` / `QAction` / `QToolBar` / `QStatusBar` | `laz::MainMenu` / `MenuItem` / `ToolBar` / `StatusBar` / `ActionList` / `CoolBar` | `wxMenuBar` / `wxMenu` / `wxToolBar` / `wxStatusBar` | 1:1 equivalent |
| Grids & Property Grid | `QTableWidget` / `QTableView` | `laz::StringGrid` (CSV/sort/`onDrawCell`) / `DrawGrid` / `ValueListEditor` | `wxGrid` / `wxPropertyGrid` | Add `VirtualTreeView` for 1M+ rows |
| Tree / Report / Shell | `QTreeWidget` / `QListView` / `QFileSystemModel` | `laz::TreeView` / `ListView` (`OwnerData`) / `ShellTreeView` / `ShellListView` | `wxTreeCtrl` / `wxListCtrl` / `wxGenericDirCtrl` | Built-in shell & virtual lists |
| System Dialogs | `QFileDialog` / `QColorDialog` / `QFontDialog` / `QMessageBox` | `OpenDialog` / `SaveDialog` / `ColorDialog` / `FontDialog` / `FindDialog` / `TaskDialog` | `wxFileDialog` / `wxDirDialog` / `wxMessageDialog` | All expose `execute()` |
| Charts | `QtCharts` / `QCustomPlot` | `full` preset **`TAChart`** (`Chart` + Line/Bar/Area/Pie series) | 3rd-party | Native `addXY` |
| System Tray / Notify | `QSystemTrayIcon` | `widgets::TrayIcon` + `laz_tray_show_balloon` / `PopupNotifier` | `wxTaskBarIcon` | 1:1 equivalent |
| Cross-Thread UI Dispatch | `QMetaObject::invokeMethod` | `laz::Runtime::runOnUI(...)` / `postToUI(token, ...)` | `wxEvtHandler::CallAfter` | Sync + `AliveToken`-safe async |
| 2D Custom Drawing | `QPainter` + `paintEvent` | `laz::PaintBox` + `laz::Canvas` (`polyline`/`blitRgba`) | `wxPaintDC` | Add `BGRABitmap` for AA vectors |
| Form Designer Files | `.ui` + `uic` | Pure-text **`.lfm` direct load** + `form.find<T>()` + `lfm-inspect.ps1` | `.xrc` | Zero `uic` codegen; zero-recompile edits |
| Layout Engine | `QVBoxLayout` / `QHBoxLayout` / `QGridLayout` | `FormLayout` / `VBox` / `HBox` + `align`/`anchors`/`margin`/`padding`/`gridLayout`/`FlowPanel` | `wxBoxSizer` / `wxGridSizer` | Covers industrial & utility layouts |
| Deep Skinning / Animation | QSS / `QPropertyAnimation` / QML | Not native (use `BGRAControls` or WebView2) | Weak | Classic native focus |
| Embedded Browser | `QWebEngineView` | `Panel::hwnd()` hosting system **Edge WebView2** | `wxWebView` | Ultra-light hybrid architecture |

---

## 5. Qt → `lazcpp` Migration Assessment & Code Equivalents

### 5.1 Great Fit for Migration (High ROI)
Expect runtime size to drop from **40+ MB to 1.7–4.7 MB**, faster cold startup, zero Qt LGPLv3/commercial licensing friction, and zero-recompile `.lfm` UI iteration:
- **Standard forms & admin consoles**: `QMainWindow`, `QDialog`, `QTabWidget`, `QSplitter`, standard inputs, menus, toolbars, status bars, tray icons, file dialogs.
- **Data tables, trees & real-time telemetry**: `QTableWidget`, `QTreeWidget`, `QListView` (100k+ virtual rows), property grids, oscilloscopes/plots (`PaintBox` or `TAChart`).
- **Heavy C++ backend + lightweight native shell**: Serial/Modbus/CAN/PLC SCADA hosts, test instrument controllers, audio/video/image tools, packet/protocol analyzers, driver panels.
- **Native GPU viewport hosts**: DirectX / OpenGL / Vulkan / FFmpeg renderers needing surrounding menus/toolbars/inspectors via `laz::Panel::hwnd()`.

### 5.2 Better to Keep Qt or Use a Hybrid Architecture
- **Heavy QML / Qt Quick**: Declarative animations, gestures, mobile-style fluid UIs.
- **Full custom QSS skinning**: Glassmorphism, fully custom scrollbars and animated cards.
- **Heavy `QGraphicsView` node/CAD editors** or complex multi-window floating docks (`QDockWidget`, unless integrating Lazarus `AnchorDocking` via `3rd-party/`).
- **Deep coupling to non-GUI Qt modules** (`QObject`/`QNetworkAccessManager`/`QtSql`/`QtMultimedia`) before decoupling to standard C++17 libraries.

> **Practical Hybrid Pattern**: If 80% of your app is classic forms/tables/trees/menus/tray and 20% needs rich modern dashboards, build the native shell in `lazcpp` and host Edge **WebView2** inside a `Panel::hwnd()` for that 20%.

### 5.3 Common Qt → `lazcpp` Code Equivalents

| Qt Widgets | `lazcpp` C++17 |
|---|---|
| `connect(btn, &QPushButton::clicked, this, [=]{ ... });` | `btn.onClick([&]{ ... });` (auto-freed on destroy/rebind, re-entrant safe) |
| `QMetaObject::invokeMethod(this, [=]{ ... }, Qt::BlockingQueuedConnection);` | `laz::Runtime::runOnUI([&]{ ... });` |
| `QMetaObject::invokeMethod(this, [=]{ ... }, Qt::QueuedConnection);` | `auto tok = form.aliveToken(); laz::Runtime::postToUI(tok, [=]{ ... });` |
| `QString` (UTF-16) | UTF-8 `std::string` (CMake auto-injects `/utf-8`) |
| `QFormLayout` / `QVBoxLayout` / `QHBoxLayout` | `laz::FormLayout` / `VBox` / `HBox` + `align`/`margin`/`padding`/`gridLayout` |
| `ui->setupUi(this)` (`.ui` + `uic`) | `form.loadFromFile("forms/Main.lfm")` + `auto btn = form.find<laz::Button>("BtnOk");` |
| `btn->setFont(...)` | `btn.font().name("Segoe UI").size(11).bold(true);` |
| `(HWND)widget->winId()` | `widget.hwnd()` |
| `QMessageBox::information(...)` | `laz::Application::showMessage(...)` or `laz::Application::messageDlg(...)` |

---

## 6. Recommended Open-Source Lazarus Libraries for `3rd-party/`

Drop any of these into `3rd-party/<name>/` with a `lazcpp_plugin.json` (see [third-party-controls.md](third-party-controls.md)) to get automatic `.lfm` support, RTTI, and strongly-typed C++17 wrappers:

### 6.1 External GitHub Libraries

| Project | GitHub Repository | License | Capability Added | Integration Tip |
|---|---|---|---|---|
| **BGRABitmap + BGRAControls** | `bgrabitmap/bgrabitmap`<br>`bgrabitmap/bgracontrols` | modified LGPL | Anti-aliased 2D vector graphics, Fluent/Material buttons, gauges & SVG | Add both unit paths to `unit_paths` |
| **VirtualTreeView (Lazarus)** | `blikblum/VirtualTreeView-Lazarus` *(also bundled in Lazarus 4.x as `laz.virtualtrees`)* | MPL 1.1 / LGPL | Million-row virtual callback tree/grid | Ideal for log viewers, DB grids, market data |
| **ATFlatControls** | `Alexey-T/ATFlatControls` | MPL 2.0 / LGPL | Modern flat tabs (`ATTabs`), flat buttons, gauge, scrollbars | Lightweight, zero external deps |
| **ATSynEdit** | `Alexey-T/ATSynEdit` | MPL 2.0 / LGPL | CudaText-grade multi-cursor/huge-file code editor | Upgrade path beyond built-in `TSynEdit` |
| **KControls** | `kryslt/KControls` | modified LGPL / MPL | `TKHexEditor` (protocol/reverse-engineering), `TKGrid`, `TKMemo` | Register individual units to keep binary tiny |
| **Eye-Candy Controls** | `cutec-chris/Eye-Candy_Controls` | modified LGPL | `TECSwitch`, `TECAccordion`, rulers, modern sliders | Blends cleanly with native themes |
| **RichMemo** | `skalogryz/richmemo` | modified LGPL | Native Win32 `TRichMemo` (RTF / multi-color logs) | Lightweight wrapper over system RichEdit |
| **WebView4Delphi** | `salvadordf/WebView4Delphi` | MIT / BSD-like | Edge WebView2 wrapper (`QWebEngineView` alternative) | Or call WebView2 C++ SDK directly via `Panel::hwnd()` |
| **SpkToolbar** | `haword/spktoolbar` | MPL / LGPL | Office-style Ribbon toolbar | For complex desktop suites |

### 6.2 Official Packages Already Bundled in Lazarus 4.4 (No Download Needed)
The first three are already integrated into `lazcpp`'s `-Preset full`:
- **`TAChart`** (built into `full`): 2D scientific/engineering line, bar, area, and pie charts;
- **`SynEdit`** (built into `full`): Lazarus IDE code editor + 7 syntax highlighters;
- **`Printer4Lazarus`** (built into `full`): print and page setup dialogs;
- **`AnchorDocking` / `laz.virtualtrees`**: bundled with Lazarus 4.4 and ready to wire into `lazcpp_full.lpi` on demand.
