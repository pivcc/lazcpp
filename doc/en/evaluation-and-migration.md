**English** | [简体中文](../选型与迁移.md)

# Evaluation, Widget Catalog & Qt Migration Guide

> This guide helps C/C++ developers and architects evaluate `lazcpp` for **Windows (Win64 / Win32, MSVC & MinGW-w64)**, **Linux (`x86_64` & `ARM64`, Qt6 / Qt5 / GTK3 / GTK2 + `openEuler 24.03 LTS`)**, and **macOS (`ARM64` Apple Silicon & `x86_64` Intel, native Cocoa)** desktop applications, covering:
> 1. Objective positioning, strengths, and honest limitations;
> 2. Side-by-side comparison with Qt 6 / wxWidgets / Dear ImGui / FLTK / WinUI 3;
> 3. Complete catalog of all **119 built-in LCL classes** + **`3rd-party/` plugin system**;
> 4. Widget-by-widget mapping table (**Qt Widgets ↔ `lazcpp` ↔ wxWidgets**);
> 5. **Qt → `lazcpp` migration decision guide**, hybrid architecture, and code equivalents;
> 6. Recommended open-source Lazarus/LCL libraries to drop into `3rd-party/`.

---

## 1. Objective Positioning & Trade-Offs

The underlying **Lazarus + Free Pascal LCL** stack has been developed for 25+ years and is used by desktop utilities such as Cheat Engine, Double Commander, PeaZip, and CudaText; `lazcpp` itself is a newer C++11–C++23 wrapper layer (see root [VERSION](../../VERSION), currently `1.6.0`) that bridges LCL via **140 C ABI v1 exports** (Additive-only within v1.x), universal `TypInfo` RTTI reflection, declarative method dispatch, re-entrant-safe event slots, `AliveToken` async dispatch, native **`sdk_static`** linking, and single-binary `sdk_embedded` packaging — tested across **11 push/PR build/smoke CI jobs** (plus `publish-release` on tags and `windows-plugin-and-full-matrix` on schedule/manual dispatch) with 1,000-cycle / 16-thread / 500k-row stress and leak gates.

### Where `lazcpp` Fits Well
- **Lightweight C++ integration**: C++ consumers do not need Lazarus or FPC installed; 4 lines of CMake handle UTF-8, HiDPI manifests, linking, and single-file embedding.
- **Four linking modes**: Dynamic load (`lazcpp::sdk`), import-lib / direct link (`lazcpp::sdk_import`), **native true static link (`lazcpp::sdk_static`, no sidecar `lazcpp` lib or runtime extraction on Windows/Linux/macOS; Linux Qt still dynamically links `libQt*Pas`)**, and **single-file static embedded (`lazcpp::sdk_embedded`)** producing ~1.7–2.0 MB Windows `/MT` EXEs (no `lazcpp.dll` or VC++ runtime DLL) or ~2.7 MB Linux Qt5 standalone binaries (`memfd_create` in-memory + bundled `libQt5Pas.so.1`).
- **Compiler-agnostic ABI**: 140-export C ABI v1 works across MSVC 2019–2026 (`/MT` & `/MD`), Clang, MinGW, and GCC.
- **Compact, prunable deployment**: `3.09–4.74 MB` DLL on Win64 (`3.48 MB` Win32, `1.57 MB` embedded `.lib`), `4.13–6.90 MB` `.so` on Linux x64 Qt5/Qt6 (`2.44–2.54 MB` embedded `.a`), `3.45–5.16 MB` `.dylib` on macOS Cocoa (`1.48–1.59 MB` `.a`), or `full` (`7.11 MB` Win64 / `9.80 MB` Linux Qt5 with `SynEdit` + `TAChart` + `Printers`).
- **Dual-mode authoring**: Write pure C++17 code (`FormLayout`/`VBox`/`HBox`/`align`) for small tools, or co-author pure-text `.lfm` layouts (humans in Lazarus IDE + AI directly editing `.lfm` with zero-recompile visual inspection).
- **Manifest-based `3rd-party/` plugins**: Add a Pascal LCL component under `3rd-party/<name>/` with a short `lazcpp_plugin.json` to get automatic `.lfm` loading, RTTI access, strongly-typed `enum class`, and C++17 headers without hand-written C exports.
- **Native handle interop**: `widget.hwnd()` returns native `HWND` on Windows (and toolkit handles `TQtWidget*`/`PGtkWidget*`/`NSView*` on Unix) so Windows apps can embed Edge WebView2, DirectX, OpenGL, Vulkan, or FFmpeg viewports directly inside any `Panel`.
- **Commercial-friendly license**: Lazarus **modified LGPL** permits closed-source commercial software *(note: Linux Qt5/Qt6 dynamically links LGPL v3 `libQt5Pas.so.1` / `libQt6Pas.so.6`, and `sdk_embedded` bundles them; see [THIRD_PARTY_NOTICES.md](../../THIRD_PARTY_NOTICES.md))*.

### Honest Limitations & Production Boundaries
1. **Classic native aesthetic**: Uses native Win32 / Qt6 / Qt5 / GTK2 / Cocoa controls — no built-in QSS/CSS stylesheet engine, rounded drop shadows, or GPU transition animations. For modern dashboards, either embed Edge WebView2 in a `Panel::hwnd()` or add `BGRAControls` via `3rd-party/`.
2. **Platform coverage**: Verified across **all 3 desktop OSes and 11 public CI build/smoke jobs** — **Windows (Win64 / Win32, MSVC & MinGW-w64)**, **Linux (`x86_64` & `ARM64`, Qt6 / low-glibc Qt5 / GTK2 / Lazarus 5.0 RC1 GTK3 + `openEuler 24.03 LTS`)** under X11/XWayland, and **macOS 15 (`ARM64` Apple Silicon & `x86_64` Intel, native Cocoa)**; pure-native Wayland is additionally covered via Weston in [`pivcc/lazcpp-lab`](https://github.com/pivcc/lazcpp-lab).
3. **Verification scope**: [tests/test_stress.cpp](../../tests/test_stress.cpp) enforces deterministic gates for re-entrancy UAF, 16-thread 8,000-post destroy races, 1,000-cycle **zero `CallbackBox` leaks** and bounded OS resource deltas (`GDI <= 16`, `USER <= 16`, `FD <= 4`, `RSS < 32 MB` Win / `< 48 MB` POSIX), 200-frame 2D FPS (macOS: 25 frames), 500k virtual lists, and malformed `.lfm` / 2 MB UTF-8 fuzzing. Multi-day real-user desktop soak, hot-plug mixed-DPI monitors, and complex CJK IME edge cases should still be included in your application's final QA.
4. **Rare non-published methods**: All `published` properties & `TNotifyEvent` events work automatically; obscure non-published `public` methods can be inspected via `scripts/scan-lcl-methods.ps1 -ClassName T...` and added in 1 JSON entry in [spec/methods.json](../../spec/methods.json).

---

## 2. Comparison With Mainstream C++ GUI Frameworks

| Dimension | **lazcpp** | **Qt 6 Widgets** | **wxWidgets** | **Dear ImGui** | **FLTK** | **WinUI 3 (C++/WinRT)** |
|---|---|---|---|---|---|---|
| **Verified Platforms** | **Win64/Win32 (MSVC+MinGW), Linux x64/ARM64 (Qt6/Qt5/GTK3/GTK2 + openEuler), macOS ARM64/x64 (Cocoa)** | Cross-platform | Cross-platform | Cross-platform (GPU) | Cross-platform | Win10 1809+ / Win11 only |
| **Release Runtime Size** *(others are typical estimates; excludes Linux system Qt/GTK)* | **3.09–4.74 MB DLL / ~1.7–2.0 MB single EXE (Win64)**<br>**3.48 MB (Win32) / 2.7 MB single binary (Linux Qt5)**<br>**3.45–5.16 MB `.dylib` / 1.48–1.59 MB `.a` (macOS Cocoa)** | ~30–45 MB+ (multi-DLL) | ~8–12 MB | ~1.5 MB (+ backend) | ~1.2 MB (static) | ~50–80+ MB (self-contained WinAppSDK) |
| **C++ Setup** | Prebuilt SDK + CMake `find_package`, no Lazarus/FPC | Install Qt / MOC | Build or link wx | Header/source + backend | Lightweight CMake/static | WinAppSDK / WinRT |
| **C++17 Ergonomics** | Header wrapper + `std::function` + typed enums | Mature signals/meta-object | Classic macro/OOP style | Concise immediate-mode API | Dated C/C++ style | Coroutines / XAML bindings |
| **Native Controls / IME / HiDPI** | Native OS backend (Win32/Cocoa/Qt/GTK) | Native/custom hybrid, mature | Native OS backend | Manual IME/theme integration | Basic widget set | Modern OS-native controls |
| **Visual Designer + AI Loop** | Pure-text `.lfm` direct load + zero-recompile PNG audit | Qt Designer `.ui` + `uic` / `QUiLoader` / QML reload | 3rd-party tools | None | FLUID (basic) | XAML designer |
| **Modern Styling / Animations** | Classic native look (use WebView2 / `BGRAControls`) | Qt Quick / QSS | Classic native look | Flexible custom drawing | Basic styling | Fluent materials & motion |
| **Commercial License** | **modified LGPL** *(Qt backends: LGPLv3 `libQt*Pas`)* | LGPLv3 / Commercial | **wxWindows** | **MIT** | **LGPL + exc.** | **MIT SDK / MS binary license** |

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
| Embedded Browser | `QWebEngineView` | `Panel::hwnd()` hosting system **Edge WebView2** (Windows) | `wxWebView` | Lightweight hybrid architecture |

---

## 5. Qt → `lazcpp` Migration Assessment & Code Equivalents

### 5.1 Great Fit for Migration (High ROI)
Expect runtime size to drop from **40+ MB to 1.7–4.7 MB**, faster cold startup, reduced Qt LGPLv3/commercial licensing friction on Win32/Cocoa/GTK *(Linux Qt5/Qt6 backends still dynamically link Qt/LGPLv3 `libQt*Pas`)*, and zero-recompile `.lfm` UI iteration:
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
| `(HWND)widget->winId()` | `widget.hwnd()` *(native `HWND` on Windows; toolkit handle on Unix)* |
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
