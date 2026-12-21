# Third-Party Notices

This file documents the third-party software and binary components used or bundled by `lazcpp` across its link modes. The `lazcpp` bridge itself is licensed under the GNU Library General Public License (LGPL) version 2 with the Lazarus static-linking exception; see [LICENSE](LICENSE) and [COPYING.LGPL](COPYING.LGPL).

## 1. Upstream Components Linked Into `lazcpp`

| Component | Upstream Source | License | Notes |
|---|---|---|---|
| **Free Pascal Compiler (FPC) RTL / FCL** (`3.2.2` baseline) | https://gitlab.com/freepascal.org/fpc/source | Modified LGPL v2 (with static-linking exception) | Linked into `lazcpp` binaries on all platforms and tiers. |
| **Lazarus LCL** (`4.4` baseline) | https://gitlab.com/freepascal.org/lazarus/lazarus | Modified LGPL v2 (with static-linking exception, `COPYING.modifiedLGPL.txt`) | Core widgetset bindings (Win32, Cocoa, Qt5, Qt6, GTK3, GTK2). |
| **Lazarus optional/heavy packages** (`LazControls`, `DateTimeCtrls`, `FreeTypeLaz`, `Printer4Lazarus`, `TAChartLazarusPkg`, and `IDEIntf` pulled transitively in `-Preset full`) | https://gitlab.com/freepascal.org/lazarus/lazarus | Modified LGPL v2 (with static-linking exception) | Included only when the corresponding feature/preset is enabled. |
| **`SynEdit`** (optional/full preset component, `components/synedit/synedit.lpk`) | https://gitlab.com/freepascal.org/lazarus/lazarus | **MPL-1.1 or GPL-2.0-or-later** *(user's choice)* | Included only when `SynEdit` / `-Preset full` is enabled. |
| **`libQt5Pas.so.1` / `libQt6Pas.so.6`** (Linux Qt5 / Qt6 C bindings, `lcl/interfaces/qt5\|qt6/cbindings`) | https://gitlab.com/freepascal.org/lazarus/lazarus | **GNU LGPL v3** *(no static-linking exception)* | Dynamically linked on Linux Qt5/Qt6 (`sdk_import`, `sdk`, `sdk_static`), and bundled inside Linux Qt5/Qt6 `sdk_embedded` archives. Corresponding source is available from the official Lazarus repository above. |
| **`TLazLedGauge`** (`3rd-party/laz_gauge/`) | Bundled in this repository | Same license as `lazcpp` (modified LGPL v2 with linking exception) | Optional manifest plugin; excluded when `-NoThirdParty` / `--no-3rdparty` is passed. |

## 2. Deployment Mode Compliance Matrix

| Link Mode | `lazcpp` Runtime | Linux Qt5 / Qt6 `libQt*Pas` Handling | Notes for Proprietary Distribution |
|---|---|---|---|
| `lazcpp::sdk_import` / `lazcpp::sdk` | Sidecar shared library (`lazcpp.dll` / `liblazcpp.so` / `liblazcpp.dylib`) | Dynamically linked against system/shipped `libQt5Pas.so.1` / `libQt6Pas.so.6` | Straightforward dynamic relinking for both `lazcpp` and Qt/QtPas. |
| `lazcpp::sdk_static` | Statically linked into host executable (`lazcpp_static.lib` / `liblazcpp_static.a`) | **On Linux Qt5/Qt6, still dynamically links `-lQt5Pas` / `-lQt6Pas`** (plus system Qt/GTK libraries) | No sidecar `lazcpp` library; satisfies modified LGPL linking exception for `lazcpp`/LCL/FPC. On Linux Qt, LGPL v3 obligations still apply to `libQt*Pas` and Qt itself. |
| `lazcpp::sdk_embedded` | Compressed shared library embedded inside host executable | **Linux Qt5/Qt6 embedded archives bundle `libQt5Pas.so.1` or `libQt6Pas.so.6`** | Proprietary apps that prefer not to satisfy LGPL v3 §4(d) relinking obligations for bundled `libQt*Pas` should use `lazcpp::sdk_import` / `lazcpp::sdk` or ship the Linux GTK3 / GTK2 backend instead. When redistributing Linux Qt5/Qt6 `sdk_embedded` binaries, include the GNU LGPL v3 and GPL v3 license texts (https://www.gnu.org/licenses/lgpl-3.0.html, https://www.gnu.org/licenses/gpl-3.0.html) and notice of corresponding source availability. |

## 3. System / Platform Libraries

- **Windows**: Links standard OS libraries (`kernel32`, `user32`, `gdi32`, `comctl32`, `comdlg32`, `shell32`, `ole32`, `dwmapi`, `uxtheme`, etc.) — not redistributed by `lazcpp`.
- **macOS**: Links system Cocoa / AppKit / Foundation frameworks — not redistributed by `lazcpp`.
- **Linux**: Links system `glibc`, X11/Wayland, and toolkit libraries (`Qt5`/`Qt6` or `GTK3`/`GTK2`, `libharfbuzz-gobject0` for GTK3) — system Qt/GTK libraries are not redistributed by `lazcpp` (only `libQt*Pas` is bundled in Linux Qt `sdk_embedded` archives).
