#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PRESET="lcl-all"
FEATURES=""
SCAN_DIR=""
NO_3RDPARTY=0
BUILD_STATIC=0
VERBOSE=0
ARCH=""

while [[ $# -gt 0 ]]; do
  case "$1" in
    --arch) ARCH="$2"; shift 2 ;;
    --preset) PRESET="$2"; shift 2 ;;
    --features) FEATURES="$2"; shift 2 ;;
    --scan-dir) SCAN_DIR="$2"; shift 2 ;;
    --no-3rdparty) NO_3RDPARTY=1; shift ;;
    --static) BUILD_STATIC=1; shift ;;
    --verbose) VERBOSE=1; shift ;;
    -h|--help)
      echo "Usage: $0 [--arch arm64|x64] [--preset minimal|standard|lcl-all|full] [--features a,b] [--scan-dir dir] [--no-3rdparty] [--static] [--verbose]"
      exit 0
      ;;
    *) echo "Unknown option: $1" >&2; exit 2 ;;
  esac
done

if [[ -z "$ARCH" ]]; then
  HOST_ARCH="$(uname -m)"
  case "$HOST_ARCH" in
    arm64|aarch64) ARCH="arm64" ;;
    x86_64|amd64)  ARCH="x64" ;;
    *) echo "Unsupported macOS arch '$HOST_ARCH'" >&2; exit 2 ;;
  esac
fi

case "$ARCH" in
  arm64) BM="DarwinArm64Cocoa"; FPC_CPU="aarch64"; LAZ_TAG="aarch64-darwin" ;;
  x64)   BM="DarwinX64Cocoa";   FPC_CPU="x86_64";  LAZ_TAG="x86_64-darwin" ;;
  *) echo "Unsupported --arch '$ARCH' (expected arm64|x64)" >&2; exit 2 ;;
esac

LAZBUILD_BIN="$(command -v lazbuild || true)"
if [[ -z "$LAZBUILD_BIN" && -n "${LAZARUS_DIR:-}" && -x "$LAZARUS_DIR/lazbuild" ]]; then
  LAZBUILD_BIN="$LAZARUS_DIR/lazbuild"
fi
if [[ -z "$LAZBUILD_BIN" && -x "/Applications/Lazarus/lazbuild" ]]; then
  LAZBUILD_BIN="/Applications/Lazarus/lazbuild"
fi
if [[ -z "$LAZBUILD_BIN" ]]; then
  echo "FAIL: lazbuild not found in PATH, LAZARUS_DIR, or /Applications/Lazarus/lazbuild" >&2
  exit 1
fi

GEN_DIR="$ROOT/build/generated"
mkdir -p "$GEN_DIR" "$ROOT/build/bin/macos-${ARCH}-cocoa" "$ROOT/build/obj/macos-${ARCH}-cocoa"

# Resolve feature set, ScanDir tree-shaking, 3rd-party plugins, and LPI selection via python3
META_OUT="$(python3 - "$ROOT" "$PRESET" "$FEATURES" "$SCAN_DIR" "$NO_3RDPARTY" <<'PY'
import json, pathlib, re, sys

root = pathlib.Path(sys.argv[1])
preset = sys.argv[2]
features_arg = sys.argv[3].strip()
scan_dir_arg = sys.argv[4].strip()
no_3rd = int(sys.argv[5]) != 0
gen_dir = root / "build" / "generated"
gen_dir.mkdir(parents=True, exist_ok=True)

class_to_feature = {
    'TForm':'core','TFrame':'core','TPanel':'core','TGroupBox':'core','TScrollBox':'core',
    'TSplitter':'core','TPageControl':'core','TTabSheet':'core','TPaintBox':'core','TImage':'core',
    'TButton':'core','TLabel':'core','TEdit':'core','TMemo':'core','TCheckBox':'core',
    'TRadioButton':'core','TListBox':'core','TComboBox':'core','TMainMenu':'core',
    'TPopupMenu':'core','TMenuItem':'core','TStatusBar':'core','TTimer':'core',
    'TFlowPanel':'ext','THeaderControl':'ext','TBevel':'ext','TShape':'ext','TScrollBar':'ext',
    'TButtonPanel':'ext','TPairSplitter':'ext','TPairSplitterSide':'ext','TNotebook':'ext','TPage':'ext',
    'TControlBar':'ext','TTabControl':'ext','TArrow':'ext','TBitBtn':'ext','TSpeedButton':'ext',
    'TColorButton':'ext','TToggleBox':'ext','TStaticText':'ext','TLabeledEdit':'ext','TMaskEdit':'ext',
    'TSpinEdit':'ext','TFloatSpinEdit':'ext','TDirectoryEdit':'ext','TFileNameEdit':'ext',
    'TDateEdit':'ext','TTimeEdit':'ext','TCalcEdit':'ext','TComboBoxEx':'ext','TCheckComboBox':'ext',
    'TColorBox':'ext','TColorListBox':'ext','TRadioGroup':'ext','TCheckGroup':'ext','TCheckListBox':'ext',
    'TProgressBar':'ext','TTrackBar':'ext','TUpDown':'ext','TToolBar':'ext','TToolButton':'ext',
    'TCoolBar':'ext','TImageList':'ext','TActionList':'ext','TAction':'ext','TIdleTimer':'ext',
    'TTrayIcon':'ext','TPopupNotifier':'ext','TApplicationProperties':'ext',
    'TStringGrid':'grids','TDrawGrid':'grids','TValueListEditor':'grids','TTreeView':'grids','TListView':'grids',
    'TDateTimePicker':'datetime','TCalendar':'datetime',
    'TOpenDialog':'dialogs','TSaveDialog':'dialogs','TSelectDirectoryDialog':'dialogs','TColorDialog':'dialogs',
    'TFontDialog':'dialogs','TFindDialog':'dialogs','TReplaceDialog':'dialogs','TTaskDialog':'dialogs',
    'TOpenPictureDialog':'dialogs','TSavePictureDialog':'dialogs','TCalculatorDialog':'dialogs','TCalendarDialog':'dialogs',
    'TShellTreeView':'shell','TShellListView':'shell','TFileListBox':'shell','TFilterComboBox':'shell',
    'TDividerBevel':'lazctrls','TExtendedNotebook':'lazctrls','TListFilterEdit':'lazctrls',
    'TListViewFilterEdit':'lazctrls','TTreeFilterEdit':'lazctrls','TCheckBoxThemed':'lazctrls','TShortPathEdit':'lazctrls',
    'TIniPropStorage':'storage','TXMLPropStorage':'storage','TJSONPropStorage':'storage',
    'TPrintDialog':'printers','TPrinterSetupDialog':'printers','TPageSetupDialog':'printers',
    'TSynEdit':'synedit','TSynCppSyn':'synedit','TSynPasSyn':'synedit','TSynHTMLSyn':'synedit',
    'TSynXMLSyn':'synedit','TSynSQLSyn':'synedit','TSynIniSyn':'synedit','TSynPythonSyn':'synedit',
    'TChart':'tachart','TLineSeries':'tachart','TBarSeries':'tachart','TAreaSeries':'tachart','TPieSeries':'tachart',
}

presets = {
    'minimal':  ['core'],
    'standard': ['core','ext','grids','datetime','dialogs'],
    'lcl-all':  ['core','ext','grids','datetime','dialogs','shell','lazctrls','storage'],
    'full':     ['core','ext','grids','datetime','dialogs','shell','lazctrls','storage','printers','synedit','tachart'],
}

all_plugins = []
tp_dir = root / "3rd-party"
if not no_3rd and tp_dir.is_dir():
    for pf in sorted(tp_dir.rglob("lazcpp_plugin.json")):
        plug = json.loads(pf.read_text(encoding="utf-8"))
        if plug.get("enabled", True) is False:
            continue
        safe = re.sub(r"[^A-Za-z0-9_]", "_", plug["name"]).upper()
        all_plugins.append({
            "name": plug["name"],
            "macro": f"LAZ_PLUGIN_{safe}",
            "unit_paths": [str((pf.parent / rel).resolve()) for rel in plug.get("unit_paths", [])],
            "units": list(plug.get("units", [])),
            "classes": list(plug.get("classes", [])),
        })

plugin_class_map = {}
for p in all_plugins:
    for c in p["classes"]:
        plugin_class_map[c] = p

enabled = set(['core'])
custom_classes = None
active_plugins = []

if scan_dir_arg:
    scan_path = pathlib.Path(scan_dir_arg)
    if not scan_path.is_absolute():
        scan_path = (root / scan_path).resolve()
    if not scan_path.exists():
        raise SystemExit(f"ScanDir not found: {scan_path}")
    found = set(['TForm', 'TFrame', 'TPanel'])
    plugin_hits = set()
    lfm_rx = re.compile(r'(?m)^\s*(?:object|inherited|inline)\s+[A-Za-z_]\w*\s*:\s*(T[A-Za-z_]\w*)')
    cpp_rx = re.compile(r'laz::(?:widgets::)?([A-Z][A-Za-z0-9_]*)')
    cls_rx = re.compile(r'"(T[A-Z][A-Za-z0-9_]*)"')
    for fp in scan_path.rglob('*'):
        if not fp.is_file() or fp.suffix.lower() not in ('.lfm','.cpp','.hpp','.h','.cc','.cxx'):
            continue
        txt = fp.read_text(encoding='utf-8', errors='ignore')
        candidates = set(lfm_rx.findall(txt)) | set(cls_rx.findall(txt))
        for m in cpp_rx.findall(txt):
            candidates.add('T' + m)
        for c in candidates:
            if c in class_to_feature:
                found.add(c)
                enabled.add(class_to_feature[c])
            elif c in plugin_class_map:
                found.add(c)
                plugin_hits.add(plugin_class_map[c]["name"])
    custom_classes = sorted(found)
    active_plugins = [p for p in all_plugins if p["name"] in plugin_hits]
elif features_arg:
    for f in features_arg.split(','):
        f = f.strip().lower()
        if f:
            enabled.add(f)
    if enabled != {'core'}:
        active_plugins = list(all_plugins)
else:
    if preset not in presets:
        raise SystemExit(f"Unsupported preset: {preset}")
    enabled.update(presets[preset])
    if preset != 'minimal':
        active_plugins = list(all_plugins)

lines = ["// Auto-generated by scripts/build-macos.sh — do not edit."]
for f in sorted(enabled):
    if f != 'core':
        lines.append(f"{{$DEFINE LAZ_FEAT_{f.upper()}}}")

fu_args = []
if active_plugins:
    lines.append("{$DEFINE LAZ_HAS_3RDPARTY}")
    uses_units = []
    reg_classes = []
    for p in active_plugins:
        lines.append(f"{{$DEFINE {p['macro']}}}")
        for up in p["unit_paths"]:
            fu_args.append(f"--opt=-Fu{up}")
        uses_units.extend(p["units"])
        for c in p["classes"]:
            reg_classes.append(f"RegClass({c});")
    (gen_dir / "laz_3rdparty_uses.inc").write_text((", " + ", ".join(uses_units)) if uses_units else "", encoding="utf-8")
    (gen_dir / "laz_3rdparty_register.inc").write_text("\n".join(reg_classes) + "\n", encoding="utf-8")

if custom_classes is not None:
    lines.append("{$DEFINE LAZ_CUSTOM_CLASS_FILTER}")
    reg_lines = ["// Auto-generated by scripts/build-macos.sh --scan-dir"] + [f"RegClass({c});" for c in custom_classes]
    (gen_dir / "laz_custom_register.inc").write_text("\n".join(reg_lines) + "\n", encoding="utf-8")

(gen_dir / "laz_active_features.inc").write_text("\n".join(lines) + "\n", encoding="utf-8")

needs_heavy = any(f in enabled for f in ('printers', 'synedit', 'tachart'))
print("LPI=" + ("src/lazcpp_full.lpi" if needs_heavy else "src/lazcpp.lpi"))
print("FEATURES=" + ",".join(sorted(enabled)))
print("PLUGINS=" + (",".join(p["name"] for p in active_plugins) if active_plugins else "none"))
if custom_classes is not None:
    print(f"SCANNED={len(custom_classes)}")
for a in fu_args:
    print("FU=" + a)
PY
)"

LPI_REL="src/lazcpp.lpi"
FEAT_LIST=""
PLUG_LIST=""
PLUGIN_FU_ARGS=()
while IFS= read -r line; do
  case "$line" in
    LPI=*) LPI_REL="${line#LPI=}" ;;
    FEATURES=*) FEAT_LIST="${line#FEATURES=}" ;;
    PLUGINS=*) PLUG_LIST="${line#PLUGINS=}" ;;
    SCANNED=*) echo "ScanDir tree-shaking: kept ${line#SCANNED=} classes" ;;
    FU=*) PLUGIN_FU_ARGS+=("${line#FU=}") ;;
  esac
done <<< "$META_OUT"

echo "=== Building lazcpp for macOS ${ARCH} (ws=cocoa, bm=$BM, preset=$PRESET, features=$FEAT_LIST, 3rd-party=$PLUG_LIST, lpi=$LPI_REL) ==="
# Work around Apple Xcode 15/16 ld_prime segfault (SIGSEGV 11) when FPC 3.2.2 links
# macOS arm64 dylibs: prefer LLVM ld64.lld when available (e.g. `brew install lld`),
# otherwise filter legacy flags before calling /usr/bin/ld.
LD_SHIM_DIR="$GEN_DIR/darwin-ld-shim"
mkdir -p "$LD_SHIM_DIR"
cat > "$LD_SHIM_DIR/ld" <<'SHIM'
#!/bin/bash
LD64_LLD="$(command -v ld64.lld 2>/dev/null || true)"
if [[ -z "$LD64_LLD" ]]; then
  for cand in /opt/homebrew/opt/lld/bin/ld64.lld /opt/homebrew/bin/ld64.lld /usr/local/opt/lld/bin/ld64.lld /usr/local/bin/ld64.lld; do
    if [[ -x "$cand" ]]; then LD64_LLD="$cand"; break; fi
  done
fi

args=()
while [[ $# -gt 0 ]]; do
  case "$1" in
    -order_file)
      shift $(( $# >= 2 ? 2 : $# )) ;;
    -no_dead_strip_inits_and_terms)
      shift ;;
    -multiply_defined)
      if [[ -n "$LD64_LLD" ]]; then
        shift $(( $# >= 2 ? 2 : $# ))
      else
        if [[ $# -ge 2 ]]; then args+=("$1" "$2"); else args+=("$1"); fi
        shift $(( $# >= 2 ? 2 : $# ))
      fi ;;
    -macosx_version_min|-macos_version_min)
      if [[ $# -ge 2 ]]; then
        if [[ -n "$LD64_LLD" ]]; then
          args+=(-platform_version macos "$2" "$2")
        else
          args+=(-macos_version_min "$2")
        fi
        shift 2
      else
        shift
      fi ;;
    *)
      args+=("$1")
      shift ;;
  esac
done

if [[ -n "$LD64_LLD" ]]; then
  exec "$LD64_LLD" "${args[@]}"
fi
exec /usr/bin/ld "${args[@]}"
SHIM
chmod +x "$LD_SHIM_DIR/ld"

# LAB-21: Patch upstream Lazarus 4.4 CocoaWSScrollers.TASyncLCLControlAdjustSizer
# UAF in implementation only (preserving interface PPU CRC) and restore on exit.
# shellcheck source=scripts/cocoa-wsscrollers-fix.sh
source "$ROOT/scripts/cocoa-wsscrollers-fix.sh"
laz_cocoa_fix_apply "$ROOT" "$ARCH" "$FPC_CPU" "$LAZ_TAG" "${LAZARUS_DIR:-}"

LAZ_ARGS=(
  "--bm=$BM"
  "--ws=cocoa"
  "--opt=-dLAZ_USE_GENERATED_FEATURES"
  "--opt=-FD$LD_SHIM_DIR"
)
if [[ -n "${LAZARUS_DIR:-}" && -d "$LAZARUS_DIR" ]]; then
  LAZ_ARGS+=("--lazarusdir=$LAZARUS_DIR")
fi
if [[ "$VERBOSE" -eq 0 ]]; then
  LAZ_ARGS+=("--opt=-vh-" "--opt=-vn-")
fi
if [[ ${#PLUGIN_FU_ARGS[@]} -gt 0 ]]; then
  LAZ_ARGS+=("${PLUGIN_FU_ARGS[@]}")
fi
LAZ_ARGS+=(
  "-B"
  "$ROOT/$LPI_REL"
)
"$LAZBUILD_BIN" "${LAZ_ARGS[@]}"

DYLIB_SRC="$ROOT/build/bin/macos-${ARCH}-cocoa/liblazcpp.dylib"
if [[ ! -f "$DYLIB_SRC" ]]; then
  echo "FAIL: Missing output $DYLIB_SRC" >&2
  exit 1
fi

laz_cocoa_fix_verify_artifact "$DYLIB_SRC"

# Strip non-exported local symbols safely, set relocatable @rpath install_name,
# and ad-hoc sign BEFORE embedding (required for Apple Silicon arm64 dlopen).
strip -x "$DYLIB_SRC" 2>/dev/null || true
install_name_tool -id "@rpath/liblazcpp.dylib" "$DYLIB_SRC"
codesign --force --sign - "$DYLIB_SRC"

EMB_LIB_SRC="$ROOT/build/bin/macos-${ARCH}-cocoa/liblazcpp_embedded.a"
bash "$ROOT/scripts/gen-embedded-lib.sh" "$DYLIB_SRC" "cocoa" "$EMB_LIB_SRC"

if [[ "$BUILD_STATIC" -eq 1 ]]; then
  STATIC_EXTRA=()
  for opt in ${PLUGIN_FU_ARGS[@]+"${PLUGIN_FU_ARGS[@]}"}; do
    STATIC_EXTRA+=("${opt#--opt=}")
  done
  bash "$ROOT/scripts/gen-static-lib-macos.sh" "$ARCH" "$LPI_REL" ${STATIC_EXTRA[@]+"${STATIC_EXTRA[@]}"}
  laz_cocoa_fix_verify_artifact "$ROOT/build/bin/macos-${ARCH}-cocoa/liblazcpp_static.a"
fi

SDK_DIR="$ROOT/build/sdk"
mkdir -p "$SDK_DIR/include" "$SDK_DIR/macos-${ARCH}"
for h in lazcpp.h lazcpp.hpp lazcpp_embedded.hpp lazcpp_widgets.hpp lazcpp_inspect.hpp; do
  [[ -f "$ROOT/include/$h" ]] && cp -f "$ROOT/include/$h" "$SDK_DIR/include/$h"
done
rm -rf "$SDK_DIR/include/lazcpp"
if [[ -d "$ROOT/include/lazcpp" ]]; then
  cp -rf "$ROOT/include/lazcpp" "$SDK_DIR/include/"
fi
cp -f "$ROOT/cmake/lazcppConfig.cmake" "$SDK_DIR/lazcppConfig.cmake"
mkdir -p "$SDK_DIR/scripts"
cp -f "$ROOT/scripts/lfm2hpp.py" "$SDK_DIR/scripts/lfm2hpp.py"
cp -f "$DYLIB_SRC" "$SDK_DIR/macos-${ARCH}/liblazcpp.dylib"
cp -f "$EMB_LIB_SRC" "$SDK_DIR/macos-${ARCH}/liblazcpp_embedded.a"
if [[ -f "$ROOT/build/bin/macos-${ARCH}-cocoa/liblazcpp_static.a" ]]; then
  cp -f "$ROOT/build/bin/macos-${ARCH}-cocoa/liblazcpp_static.a" "$SDK_DIR/macos-${ARCH}/liblazcpp_static.a"
  cp -f "$ROOT/build/bin/macos-${ARCH}-cocoa/lazcpp_static_deps.cmake" "$SDK_DIR/macos-${ARCH}/lazcpp_static_deps.cmake"
  [[ -f "$ROOT/build/bin/macos-${ARCH}-cocoa/static_reg_classes.txt" ]] && cp -f "$ROOT/build/bin/macos-${ARCH}-cocoa/static_reg_classes.txt" "$SDK_DIR/macos-${ARCH}/static_reg_classes.txt"
fi

SIZE_MB=$(python3 -c "import os; print(f'{os.path.getsize(\"$DYLIB_SRC\")/(1024*1024):.2f}')")
EXPORTS=$(nm -gU "$DYLIB_SRC" | grep -E ' T _laz_' | wc -l | tr -d ' ')
echo "PASS: built $DYLIB_SRC (${SIZE_MB} MB, ${EXPORTS} laz_* exports) -> $SDK_DIR/macos-${ARCH}/liblazcpp.dylib"
