#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
WS="qt5"
PRESET="lcl-all"
FEATURES=""
SCAN_DIR=""
NO_3RDPARTY=0
BUILD_STATIC=0
VERBOSE=0

while [[ $# -gt 0 ]]; do
  case "$1" in
    --ws) WS="$2"; shift 2 ;;
    --preset) PRESET="$2"; shift 2 ;;
    --features) FEATURES="$2"; shift 2 ;;
    --scan-dir) SCAN_DIR="$2"; shift 2 ;;
    --no-3rdparty) NO_3RDPARTY=1; shift ;;
    --static) BUILD_STATIC=1; shift ;;
    --verbose) VERBOSE=1; shift ;;
    -h|--help)
      echo "Usage: $0 [--ws qt5|qt6|gtk2|gtk3] [--preset minimal|standard|lcl-all|full] [--features a,b] [--scan-dir dir] [--no-3rdparty] [--static] [--verbose]"
      exit 0
      ;;
    *) echo "Unknown option: $1" >&2; exit 2 ;;
  esac
done

HOST_ARCH="$(uname -m)"
case "$HOST_ARCH" in
  aarch64|arm64) ARCH="arm64" ;;
  x86_64|amd64)  ARCH="x64" ;;
  *) echo "Unsupported Linux arch '$HOST_ARCH'" >&2; exit 2 ;;
esac

case "${ARCH}-${WS}" in
  x64-gtk2)   BM="Linux64Gtk2" ;;
  x64-gtk3)   BM="Linux64Gtk3" ;;
  x64-qt5)    BM="Linux64Qt5" ;;
  x64-qt6)    BM="Linux64Qt6" ;;
  arm64-gtk2) BM="LinuxArm64Gtk2" ;;
  arm64-gtk3) BM="LinuxArm64Gtk3" ;;
  arm64-qt5)  BM="LinuxArm64Qt5" ;;
  arm64-qt6)  BM="LinuxArm64Qt6" ;;
  *) echo "Unsupported target '${ARCH}-${WS}'" >&2; exit 2 ;;
esac

GEN_DIR="$ROOT/build/generated"
mkdir -p "$GEN_DIR" "$ROOT/build/bin/linux-${ARCH}-${WS}" "$ROOT/build/obj/linux-${ARCH}-${WS}"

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

# Discover 3rd-party plugins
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

lines = ["// Auto-generated by scripts/build-linux.sh — do not edit."]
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
    reg_lines = ["// Auto-generated by scripts/build-linux.sh --scan-dir"] + [f"RegClass({c});" for c in custom_classes]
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

echo "=== Building lazcpp for Linux ${ARCH} (ws=$WS, bm=$BM, preset=$PRESET, features=$FEAT_LIST, 3rd-party=$PLUG_LIST, lpi=$LPI_REL) ==="
EXTRA_OPTS=("-dLAZ_USE_GENERATED_FEATURES")
if [[ "$VERBOSE" -eq 0 ]]; then
  EXTRA_OPTS+=("-vh-" "-vn-")
fi
if [[ ${#PLUGIN_FU_ARGS[@]} -gt 0 ]]; then
  for fu in "${PLUGIN_FU_ARGS[@]}"; do
    EXTRA_OPTS+=("${fu#--opt=}")
  done
fi

LAZBUILD_BIN="lazbuild"
if [[ -n "${LAZARUS_DIR:-}" && -x "$LAZARUS_DIR/lazbuild" ]]; then
  LAZBUILD_BIN="$LAZARUS_DIR/lazbuild"
fi
LAZ_DIR_ARGS=()
if [[ -n "${LAZARUS_DIR:-}" && -d "$LAZARUS_DIR" ]]; then
  LAZ_DIR_ARGS+=("--lazarusdir=$LAZARUS_DIR")
fi

LAZBUILD_HELP="$("$LAZBUILD_BIN" --help 2>&1 || true)"
if [[ "$LAZBUILD_HELP" == *"--opt="* ]]; then
  LAZ_ARGS=("${LAZ_DIR_ARGS[@]}" "--bm=$BM" "--ws=$WS")
  for opt in "${EXTRA_OPTS[@]}"; do
    LAZ_ARGS+=("--opt=$opt")
  done
  LAZ_ARGS+=("-B" "$ROOT/$LPI_REL")
  "$LAZBUILD_BIN" "${LAZ_ARGS[@]}"
else
  # Compatibility path for Lazarus 3.0 lazbuild (e.g., Ubuntu 24.04 ARM64) which lacks --opt.
  TMP_LPI="$ROOT/src/.lazcpp_build_tmp.lpi"
  TMP_RES="$ROOT/src/.lazcpp_build_tmp.res"
  trap 'rm -f "$TMP_LPI" "$TMP_RES"' EXIT
  python3 - "$ROOT/$LPI_REL" "$TMP_LPI" "$BM" "${EXTRA_OPTS[@]}" <<'PY'
import sys, xml.etree.ElementTree as ET
src_lpi, dst_lpi, bm, opts = sys.argv[1], sys.argv[2], sys.argv[3], " ".join(sys.argv[4:])
tree = ET.parse(src_lpi)
root = tree.getroot()
for item in root.findall(".//BuildModes/Item"):
    if item.attrib.get("Name") == bm:
        co = item.find("CompilerOptions")
        if co is None:
            co = ET.SubElement(item, "CompilerOptions")
        other = co.find("Other")
        if other is None:
            other = ET.SubElement(co, "Other")
        cust = other.find("CustomOptions")
        if cust is None:
            cust = ET.SubElement(other, "CustomOptions")
        prev = cust.attrib.get("Value", "").strip()
        cust.set("Value", (prev + " " + opts).strip() if prev else opts)
        break
tree.write(dst_lpi, encoding="utf-8", xml_declaration=True)
PY
  "$LAZBUILD_BIN" "${LAZ_DIR_ARGS[@]}" "--bm=$BM" "--ws=$WS" -B "$TMP_LPI"
  rm -f "$TMP_LPI"
fi

SO_SRC="$ROOT/build/bin/linux-${ARCH}-${WS}/liblazcpp.so"
if [[ ! -f "$SO_SRC" ]]; then
  echo "FAIL: Missing output $SO_SRC" >&2
  exit 1
fi

EMB_LIB_SRC="$ROOT/build/bin/linux-${ARCH}-${WS}/liblazcpp_embedded.a"
bash "$ROOT/scripts/gen-embedded-lib.sh" "$SO_SRC" "$WS" "$EMB_LIB_SRC"

if [[ "$BUILD_STATIC" -eq 1 ]]; then
  STATIC_EXTRA=()
  for opt in "${EXTRA_OPTS[@]}"; do
    [[ "$opt" == -Fu* ]] && STATIC_EXTRA+=("$opt")
  done
  bash "$ROOT/scripts/gen-static-lib-linux.sh" "$WS" "$ARCH" "$LPI_REL" "${STATIC_EXTRA[@]}"
fi

SDK_DIR="$ROOT/build/sdk"
mkdir -p "$SDK_DIR/include" "$SDK_DIR/linux-${ARCH}"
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
cp -f "$SO_SRC" "$SDK_DIR/linux-${ARCH}/liblazcpp.so"
cp -f "$EMB_LIB_SRC" "$SDK_DIR/linux-${ARCH}/liblazcpp_embedded.a"
if [[ -f "$ROOT/build/bin/linux-${ARCH}-${WS}/liblazcpp_static.a" ]]; then
  cp -f "$ROOT/build/bin/linux-${ARCH}-${WS}/liblazcpp_static.a" "$SDK_DIR/linux-${ARCH}/liblazcpp_static.a"
  cp -f "$ROOT/build/bin/linux-${ARCH}-${WS}/lazcpp_static_deps.cmake" "$SDK_DIR/linux-${ARCH}/lazcpp_static_deps.cmake"
  [[ -f "$ROOT/build/bin/linux-${ARCH}-${WS}/static_reg_classes.txt" ]] && cp -f "$ROOT/build/bin/linux-${ARCH}-${WS}/static_reg_classes.txt" "$SDK_DIR/linux-${ARCH}/static_reg_classes.txt"
fi

SIZE_MB=$(python3 -c "import os; print(f'{os.path.getsize(\"$SO_SRC\")/(1024*1024):.2f}')")
EXPORTS=$(nm -D --defined-only "$SO_SRC" | grep -E ' T laz_' | wc -l)
echo "PASS: built $SO_SRC (${SIZE_MB} MB, ${EXPORTS} laz_* exports) -> $SDK_DIR/linux-${ARCH}/liblazcpp.so"
