#!/usr/bin/env bash
set -euo pipefail

WS="${1:-qt5}"
ARCH="${2:-}"
LPI_REL="${3:-src/lazcpp.lpi}"
if [[ $# -ge 3 ]]; then shift 3; else shift $#; fi
EXTRA_OPTS=("$@")

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
if [[ -z "$ARCH" ]]; then
  case "$(uname -m)" in
    aarch64|arm64) ARCH="arm64" ;;
    x86_64|amd64)  ARCH="x64" ;;
    *) echo "Unsupported Linux arch '$(uname -m)'" >&2; exit 2 ;;
  esac
fi

case "$ARCH" in
  arm64) FPC_CPU="aarch64"; LAZ_TAG="aarch64-linux" ;;
  x64)   FPC_CPU="x86_64";  LAZ_TAG="x86_64-linux" ;;
  *) echo "Unsupported arch '$ARCH'" >&2; exit 2 ;;
esac

GEN_DIR="$ROOT/build/generated"
python3 "$ROOT/scripts/gen-static-exports.py" "$GEN_DIR/laz_static_exports.pas"

OUT_DIR="$ROOT/build/obj-static/linux-${ARCH}-${WS}"
rm -rf "$OUT_DIR"
mkdir -p "$OUT_DIR/fpc" "$OUT_DIR/clean"

FU_ARGS=(
  "-Fu${ROOT}/src"
  "-Fu${GEN_DIR}"
)

if [[ "$LPI_REL" == *"full"* && -f "$ROOT/build/obj/linux-${ARCH}-${WS}-full/lazcpp.compiled" ]]; then
  COMPILED_XML="$ROOT/build/obj/linux-${ARCH}-${WS}-full/lazcpp.compiled"
else
  COMPILED_XML="$ROOT/build/obj/linux-${ARCH}-${WS}/lazcpp.compiled"
fi
if [[ -f "$COMPILED_XML" ]]; then
  echo "Reading exact -Fu unit paths from $COMPILED_XML"
  while IFS= read -r fu; do
    [[ -n "$fu" ]] && FU_ARGS+=("$fu")
  done < <(python3 - "$COMPILED_XML" <<'PY'
import shlex, sys, xml.etree.ElementTree as ET
tree = ET.parse(sys.argv[1])
p = tree.find("Params")
if p is not None:
    for tok in shlex.split(p.attrib.get("Value", "")):
        if tok.startswith("-Fu"):
            print(tok)
PY
)
else
  LAZ_DIR="${LAZARUS_DIR:-}"
  if [[ -z "$LAZ_DIR" ]]; then
    for cand in /usr/lib/lazarus/default /usr/lib/lazarus/*; do
      if [[ -d "$cand/lcl/units/$LAZ_TAG" || -d "$cand/units/$LAZ_TAG" ]]; then LAZ_DIR="$cand"; break; fi
    done
  fi
  if [[ -z "$LAZ_DIR" ]]; then
    echo "FAIL: Neither $COMPILED_XML nor Lazarus units for $LAZ_TAG found (set LAZARUS_DIR)" >&2
    exit 1
  fi
  FU_ARGS+=(
    "-Fu${HOME}/.lazarus/lib/LazControls/lib/${LAZ_TAG}/${WS}"
    "-Fu${HOME}/.lazarus/lib/units/${LAZ_TAG}/${WS}"
    "-Fu${HOME}/.lazarus/lib/DateTimeCtrls/lib/${LAZ_TAG}/${WS}"
    "-Fu${HOME}/.lazarus/lib/LCLBase/units/${LAZ_TAG}"
    "-Fu${HOME}/.lazarus/lib/FreeTypeLaz/lib/${LAZ_TAG}"
    "-Fu${LAZ_DIR}/components/lazcontrols/lib/${LAZ_TAG}/${WS}"
    "-Fu${LAZ_DIR}/lcl/units/${LAZ_TAG}/${WS}"
    "-Fu${LAZ_DIR}/components/datetimectrls/lib/${LAZ_TAG}/${WS}"
    "-Fu${LAZ_DIR}/lcl/units/${LAZ_TAG}"
    "-Fu${LAZ_DIR}/components/freetype/lib/${LAZ_TAG}"
    "-Fu${LAZ_DIR}/components/lazutils/lib/${LAZ_TAG}"
    "-Fu${LAZ_DIR}/packager/units/${LAZ_TAG}"
    "-Fu${LAZ_DIR}/units/${LAZ_TAG}/${WS}"
    "-Fu${LAZ_DIR}/units/${LAZ_TAG}"
  )
  if [[ "$LPI_REL" == *"full"* ]]; then
    FU_ARGS+=(
      "-Fu${LAZ_DIR}/components/printers/lib/${LAZ_TAG}/${WS}"
      "-Fu${LAZ_DIR}/components/synedit/units/${LAZ_TAG}/${WS}"
      "-Fu${LAZ_DIR}/components/tachart/lib/${LAZ_TAG}/${WS}"
    )
  fi
fi

if [[ ${#EXTRA_OPTS[@]} -eq 0 && -d "$ROOT/3rd-party" ]]; then
  while IFS= read -r pp; do
    [[ -n "$pp" && -d "$pp" ]] && FU_ARGS+=("-Fu${pp}")
  done < <(python3 - "$ROOT" <<'PY'
import json, pathlib, sys
root = pathlib.Path(sys.argv[1])
tp = root / "3rd-party"
for pf in sorted(tp.rglob("lazcpp_plugin.json")):
    plug = json.loads(pf.read_text(encoding="utf-8"))
    if plug.get("enabled", True) is False:
        continue
    for rel in plug.get("unit_paths", []):
        print((pf.parent / rel).resolve())
PY
)
fi
VALID_FU=()
for a in "${FU_ARGS[@]}"; do
  p="${a#-Fu}"
  if [[ -d "$p" ]]; then
    DUP=0
    for e in ${VALID_FU[@]+"${VALID_FU[@]}"}; do [[ "$e" == "$a" ]] && DUP=1 && break; done
    [[ "$DUP" -eq 0 ]] && VALID_FU+=("$a")
  fi
done

echo "=== [Linux ${ARCH} ${WS} static] Step 1: Compile lazcpp.lpr (-dLAZ_STATIC_LIB -sh) ==="
(
  cd "$OUT_DIR/fpc"
  fpc "-P${FPC_CPU}" -Tlinux -MObjFPC -Scghi -O2 -CX -XX -fPIC -vh- -vn- \
    "-Fi${GEN_DIR}" "-Fi${OUT_DIR}/fpc" \
    ${VALID_FU[@]+"${VALID_FU[@]}"} \
    ${EXTRA_OPTS[@]+"${EXTRA_OPTS[@]}"} \
    -dLCL "-dLCL${WS}" -dLAZ_USE_GENERATED_FEATURES -dLAZ_STATIC_LIB \
    "-FU${OUT_DIR}/fpc" "-FE${OUT_DIR}/fpc" \
    -sh "$ROOT/src/lazcpp.lpr"
)

PPAS="$(find "$OUT_DIR/fpc" -maxdepth 1 -name 'ppas*.sh' -type f | head -n 1 || true)"
if [[ -n "$PPAS" ]] && grep -q '^echo Assembling ' "$PPAS"; then
  sed '/^echo Linking /,$d' "$PPAS" > "$OUT_DIR/asm_only.sh"
  (cd "$OUT_DIR/fpc" && sh "$OUT_DIR/asm_only.sh")
fi

LR="$(find "$OUT_DIR/fpc" -maxdepth 1 -name 'link*.res' -type f | head -n 1 || true)"
if [[ -z "$LR" ]]; then
  echo "FAIL: link*.res not found in $OUT_DIR/fpc" >&2
  exit 1
fi

python3 - "$LR" "$OUT_DIR/fpc" "$OUT_DIR/clean" << 'PY' > "$OUT_DIR/objs.list"
import os, re, shutil, subprocess, sys
lr, fpc_dir, clean_dir = sys.argv[1], sys.argv[2], sys.argv[3]
txt = open(lr, "r", encoding="utf-8", errors="replace").read()
idx = 0
for m in re.finditer(r"INPUT\(([^)]+)\)", txt):
    for line in m.group(1).splitlines():
        p = line.strip().strip('"')
        if not p or p.startswith("-"):
            continue
        if not os.path.isabs(p):
            cand = os.path.join(fpc_dir, os.path.basename(p))
            p = cand if os.path.exists(cand) else os.path.abspath(p)
        base = os.path.basename(p)
        if base.startswith("crt"):
            continue
        if not (base.endswith(".o") or base.endswith(".or")):
            continue
        dst = os.path.join(clean_dir, f"{idx:03d}_{base}")
        shutil.copy2(p, dst)
        if base in ("si_dll.o", "dllprt0.o"):
            subprocess.check_call([
                "objcopy",
                "--redefine-sym", "_start=__fpc_unused_start",
                "--redefine-sym", "__data_start=__fpc_unused_data_start",
                "--redefine-sym", "data_start=__fpc_unused_data_start2",
                "--strip-debug",
                dst,
            ])
        elif not base.endswith(".or"):
            subprocess.check_call(["objcopy", "--strip-debug", dst])
        print(dst)
        idx += 1
PY

BIN_DIR="$ROOT/build/bin/linux-${ARCH}-${WS}"
mkdir -p "$BIN_DIR"
CLASSES_OUT="$BIN_DIR/static_reg_classes.txt"
EXTRA_OBJS="$OUT_DIR/extra_objs.list"
STUB_FPC_ARGS="$(python3 - "$FPC_CPU" "$GEN_DIR" "$OUT_DIR/fpc" "$WS" ${VALID_FU[@]+"${VALID_FU[@]}"} <<'PY'
import json, sys
cpu, gen_dir, fpc_out, ws = sys.argv[1:5]
fu = sys.argv[5:]
args = [f"-P{cpu}", "-Tlinux", "-MObjFPC", "-Scghi", "-O2", "-CX", "-XX", "-fPIC", "-vh-", "-vn-",
        f"-Fi{gen_dir}", f"-Fi{fpc_out}", *fu, "-dLCL", f"-dLCL{ws}", "-dLAZ_USE_GENERATED_FEATURES", "-dLAZ_STATIC_LIB"]
print(json.dumps(args))
PY
)"
echo "=== [Linux ${ARCH} ${WS} static] Step 1b: Generate lazy registration stubs (B-21) ==="
python3 "$ROOT/scripts/gen-static-lazy-stubs.py" \
  --root "$ROOT" \
  --fpc fpc \
  --fpc-args "$STUB_FPC_ARGS" \
  --core-obj "$OUT_DIR/fpc/lazcpp.o" \
  --core-objs-file "$OUT_DIR/objs.list" \
  --features-inc "$GEN_DIR/laz_active_features.inc" \
  --work-dir "$OUT_DIR/lazy" \
  --obj-fmt elf \
  --ws "$WS" \
  --out-classes "$CLASSES_OUT" \
  --out-extra-objs "$EXTRA_OBJS"

if [[ -f "$EXTRA_OBJS" ]]; then
  while IFS= read -r eo; do
    [[ -n "$eo" && -f "$eo" ]] || continue
    bn="$(basename "$eo")"
    dst="$OUT_DIR/clean/ext_${bn}"
    cp -f "$eo" "$dst"
    objcopy --strip-debug "$dst" || true
    echo "$dst" >> "$OUT_DIR/objs.list"
  done < "$EXTRA_OBJS"
fi

QUEUE_OBJ="$OUT_DIR/laz_static_reg_queue.o"
cc -c -O2 -fPIC "$ROOT/src/laz_static_reg_queue.c" -o "$QUEUE_OBJ"
echo "$QUEUE_OBJ" >> "$OUT_DIR/objs.list"
EAGER_OBJ="$OUT_DIR/laz_static_eager_anchor.o"
cc -c -O2 -fPIC "$ROOT/src/laz_static_eager_anchor.c" -o "$EAGER_OBJ"
echo "$EAGER_OBJ" >> "$OUT_DIR/objs.list"

ARCHIVE_OUT="$BIN_DIR/liblazcpp_static.a"
rm -f "$ARCHIVE_OUT"
xargs -d '\n' -a "$OUT_DIR/objs.list" ar rcs "$ARCHIVE_OUT"

DEPS_OUT="$BIN_DIR/lazcpp_static_deps.cmake"
python3 - "$LR" "$DEPS_OUT" << 'PY'
import re, sys
lr, out_path = sys.argv[1], sys.argv[2]
txt = open(lr, "r", encoding="utf-8", errors="replace").read()
seen = []
for m in re.finditer(r"(?:INPUT|GROUP)\(([^)]+)\)", txt):
    for line in m.group(1).splitlines():
        p = line.strip()
        if p.startswith("-l") and p != "-lc" and p not in seen:
            seen.append(p)
with open(out_path, "w", encoding="utf-8") as f:
    f.write("# Auto-generated by scripts/gen-static-lib-linux.sh\n")
    f.write("set(LAZCPP_STATIC_SYS_LIBS " + " ".join(seen) + ")\n")
    f.write("set(LAZCPP_STATIC_LINK_OPTS -Wl,--gc-sections)\n")
print("System libs:", " ".join(seen))
PY

# Sync into build/sdk if already assembled so consumers find lazcpp::sdk_static immediately
if [[ -d "$ROOT/build/sdk/linux-${ARCH}" ]]; then
  cp -f "$ARCHIVE_OUT" "$ROOT/build/sdk/linux-${ARCH}/liblazcpp_static.a"
  cp -f "$DEPS_OUT" "$ROOT/build/sdk/linux-${ARCH}/lazcpp_static_deps.cmake"
  [[ -f "$CLASSES_OUT" ]] && cp -f "$CLASSES_OUT" "$ROOT/build/sdk/linux-${ARCH}/static_reg_classes.txt"
fi

SIZE_MB=$(python3 -c "import os; print(f'{os.path.getsize(\"$ARCHIVE_OUT\")/(1024*1024):.2f}')")
echo "PASS: generated $ARCHIVE_OUT (${SIZE_MB} MB, $(wc -l < "$OUT_DIR/objs.list") objects)"
