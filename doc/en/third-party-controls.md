**English** | [简体中文](../第三方控件接入.md)

# Third-Party Lazarus / Delphi Control Integration (`3rd-party/` Plugin System)

`lazcpp` provides a manifest-based plugin discovery mechanism under `3rd-party/`. Drop any Pascal LCL control into `3rd-party/<plugin>/` with a short `lazcpp_plugin.json`, rebuild (`.\build.bat` or `bash scripts/build-linux.sh`), and you automatically get:

1. **Compiled into the runtime** (Windows Win64/Win32, Linux `x64`/`ARM64`, and macOS `arm64`/`x64` automatically add `-Fu` paths and `uses`);
2. **Native `.lfm` instantiation** (`object MyGauge: TLazLedGauge`);
3. **Automatic RTTI property & `TNotifyEvent` access** (zero C wrapper code needed);
4. **Auto-generated strongly-typed C++17 classes & `enum class` types** inside `include/lazcpp_widgets.hpp` (`laz::widgets::*` & `laz::enums::*`);
5. **Optional declarative `public` methods** merged into `laz_call_method` (**keeping the C ABI frozen at 140 exports**);
6. **Pruning compatibility**: excluded by `minimal` / `-NoThirdParty` (`--no-3rdparty`), and automatically tree-shaken by `-ScanDir` / `--scan-dir`.

---

## 1. Bundled Example: `3rd-party/laz_gauge/`

The repository includes a self-contained industrial widget plugin at [3rd-party/laz_gauge/](../../3rd-party/laz_gauge/):

```text
3rd-party/
├── README.md
└── laz_gauge/
    ├── lazcpp_plugin.json      # 28-line manifest (paths, units, classes & 2 public methods)
    ├── README.md               # Plugin notes and C++ / .lfm usage examples
    └── src/
        └── laz_led_gauge.pas   # ~280-line pure LCL custom-drawn TLazLedGauge
```

It demonstrates every common third-party scenario:
- Custom enum `TLazLedStyle = (lsFlat, lsRounded, lsSegmented)` → `laz::enums::TLazLedStyle`;
- Published properties (`MinValue`, `MaxValue`, `Position`, `WarnThreshold`, `BarColor`, `WarnColor`, `BackColor`, `ShowPercent`, `Style`);
- Custom event `OnThresholdReached: TNotifyEvent` → `onThresholdReached(std::function<void()>)`;
- Non-published `public` methods `PeakValue` / `ResetPeak` → `peakValue()` / `resetPeak()`.

---

## 2. Adding Any Open-Source Lazarus Control (e.g., `ATFlatControls`, `BGRAControls`, `KControls`)

### Step 1: Place the source under `3rd-party/<name>/`

### Step 2: Create `3rd-party/<name>/lazcpp_plugin.json`

```json
{
  "name": "atflatcontrols",
  "description": "ATFlatControls flat tabs, buttons, and gauge",
  "unit_paths": ["atflatcontrols"],
  "units": ["ATGauge", "ATTabs"],
  "classes": ["TATGauge", "TATTabs"],
  "methods": [
    {
      "class": "TATTabs",
      "applies_to": ["TATTabs"],
      "name": "addTab",
      "id": "AddTab",
      "args": [{"name": "index", "type": "int64"}, {"name": "caption", "type": "string"}],
      "ret": "void",
      "pascal": "TATTabs(Obj).AddTab(ArgI(0), ArgS(1));"
    }
  ]
}
```

Fields: `name` (unique alphanumeric identifier), `enabled` (optional, default `true`), `unit_paths` (relative `-Fu` paths), `units` (Pascal units to `uses`), `classes` (`TComponent` subclasses to register), `methods` (optional declarative `public` methods matching `spec/methods.json`).

### Step 3: Rebuild & Auto-Generate C++17 Headers

```powershell
# Windows (Win64 + Win32 + auto-update include/lazcpp_widgets.hpp)
.\build.bat -Arch all

# Exclude all 3rd-party plugins
.\build.bat -Arch x64 -NoThirdParty

# Tree-shake: include plugin ONLY if referenced by your app's .lfm or .cpp
.\build.bat -Arch x64 -ScanDir examples\my_app
```

```bash
# Linux / macOS
bash scripts/build-linux.sh --ws qt5 --preset lcl-all
bash scripts/build-macos.sh --preset lcl-all
```

### Step 4: Use Directly in C++17 or `.lfm`

```cpp
#include "lazcpp_widgets.hpp"

auto g = panel.add<laz::widgets::LazLedGauge>().bounds(16, 16, 260, 28)
              .style(laz::enums::TLazLedStyle::lsSegmented)
              .warnThreshold(80)
              .position(86);
int64_t peak = g.peakValue();
g.resetPeak();
```

```pascal
  object GaugeTemp: TLazLedGauge
    Left = 16
    Top = 16
    Width = 260
    Height = 28
    Style = lsSegmented
    WarnThreshold = 80
    Position = 72
  end
```
