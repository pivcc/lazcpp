#!/usr/bin/env bash
set -euo pipefail

ARCH="${1:-}"
LPI_REL="${2:-src/lazcpp.lpi}"
if [[ $# -ge 2 ]]; then shift 2; else shift $#; fi
EXTRA_OPTS=("$@")

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
if [[ -z "$ARCH" ]]; then
  case "$(uname -m)" in
    arm64|aarch64) ARCH="arm64" ;;
    x86_64|amd64)  ARCH="x64" ;;
    *) echo "Unsupported macOS arch '$(uname -m)'" >&2; exit 2 ;;
  esac
fi

case "$ARCH" in
  arm64) FPC_CPU="aarch64"; LAZ_TAG="aarch64-darwin" ;;
  x64)   FPC_CPU="x86_64";  LAZ_TAG="x86_64-darwin" ;;
  *) echo "Unsupported arch '$ARCH'" >&2; exit 2 ;;
esac

LAZ_DIR="${LAZARUS_DIR:-}"
if [[ -z "$LAZ_DIR" ]]; then
  for cand in /Applications/Lazarus "$HOME/lazarus-4.4" /opt/lazarus; do
    if [[ -d "$cand/lcl/units/$LAZ_TAG" ]]; then LAZ_DIR="$cand"; break; fi
  done
fi
if [[ -z "$LAZ_DIR" || ! -d "$LAZ_DIR/lcl/units/$LAZ_TAG" ]]; then
  echo "FAIL: Lazarus units for $LAZ_TAG not found (set LAZARUS_DIR)" >&2
  exit 1
fi

GEN_DIR="$ROOT/build/generated"
python3 "$ROOT/scripts/gen-static-exports.py" "$GEN_DIR/laz_static_exports.pas"

OUT_DIR="$ROOT/build/obj-static/macos-${ARCH}-cocoa"
rm -rf "$OUT_DIR"
mkdir -p "$OUT_DIR/fpc" "$OUT_DIR/clean"

FU_ARGS=(
  "-Fu${ROOT}/src"
  "-Fu${GEN_DIR}"
  "-Fu${LAZ_DIR}/components/lazcontrols/lib/${LAZ_TAG}/cocoa"
  "-Fu${LAZ_DIR}/lcl/units/${LAZ_TAG}/cocoa"
  "-Fu${LAZ_DIR}/components/datetimectrls/lib/${LAZ_TAG}/cocoa"
  "-Fu${LAZ_DIR}/lcl/units/${LAZ_TAG}"
  "-Fu${LAZ_DIR}/components/freetype/lib/${LAZ_TAG}"
  "-Fu${LAZ_DIR}/components/lazutils/lib/${LAZ_TAG}"
  "-Fu${LAZ_DIR}/packager/units/${LAZ_TAG}"
)
if [[ "$LPI_REL" == *"full"* ]]; then
  FU_ARGS+=(
    "-Fu${LAZ_DIR}/components/printers/lib/${LAZ_TAG}/cocoa"
    "-Fu${LAZ_DIR}/components/synedit/units/${LAZ_TAG}/cocoa"
    "-Fu${LAZ_DIR}/components/tachart/lib/${LAZ_TAG}/cocoa"
  )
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
  [[ -d "$p" ]] && VALID_FU+=("$a")
done

echo "=== [macOS ${ARCH} Cocoa static] Step 1: Compile lazcpp.lpr (-dLAZ_STATIC_LIB -sh) ==="
# shellcheck source=scripts/cocoa-wsscrollers-fix.sh
source "$ROOT/scripts/cocoa-wsscrollers-fix.sh"
laz_cocoa_fix_apply "$ROOT" "$ARCH" "$FPC_CPU" "$LAZ_TAG" "$LAZ_DIR"
(
  cd "$OUT_DIR/fpc"
  fpc "-P${FPC_CPU}" -Tdarwin -MObjFPC -Scghi -O2 -CX -XX -vh- -vn- \
    "-Fi${GEN_DIR}" "-Fi${OUT_DIR}/fpc" \
    ${VALID_FU[@]+"${VALID_FU[@]}"} \
    ${EXTRA_OPTS[@]+"${EXTRA_OPTS[@]}"} \
    -dLCL -dLCLcocoa -dLAZ_USE_GENERATED_FEATURES -dLAZ_STATIC_LIB \
    "-FU${OUT_DIR}/fpc" "-FE${OUT_DIR}/fpc" \
    -sh "$ROOT/src/lazcpp.lpr"
)

PPAS="$(find "$OUT_DIR/fpc" -maxdepth 1 -name 'ppas*.sh' -type f | head -n 1 || true)"
LR="$(find "$OUT_DIR/fpc" -maxdepth 1 -name 'link[0-9]*.res' -type f | head -n 1 || true)"
LFL="$(find "$OUT_DIR/fpc" -maxdepth 1 -name 'linkfiles*.res' -type f | head -n 1 || true)"
if [[ -z "$PPAS" || -z "$LR" || -z "$LFL" ]]; then
  echo "FAIL: ppas.sh, link*.res, or linkfiles*.res not found in $OUT_DIR/fpc" >&2
  exit 1
fi
if grep -q '^echo Assembling ' "$PPAS"; then
  sed '/^echo Linking /,$d' "$PPAS" > "$OUT_DIR/asm_only.sh"
  (cd "$OUT_DIR/fpc" && sh "$OUT_DIR/asm_only.sh")
fi

BIN_DIR="$ROOT/build/bin/macos-${ARCH}-cocoa"
mkdir -p "$BIN_DIR"
ARCHIVE_OUT="$BIN_DIR/liblazcpp_static.a"
DEPS_OUT="$BIN_DIR/lazcpp_static_deps.cmake"

python3 - "$LFL" "$LR" "$OUT_DIR/fpc" "$OUT_DIR/clean" "$OUT_DIR/objs.list" "$DEPS_OUT" << 'PY'
import os, shlex, shutil, subprocess, sys
lfl, lr, fpc_dir, clean_dir, objs_out, deps_out = sys.argv[1:7]

objs = []
for raw in open(lfl, "r", encoding="utf-8", errors="replace"):
    p = raw.strip().strip('"')
    if not p or p.startswith("#"):
        continue
    if not os.path.isabs(p):
        cand = os.path.join(fpc_dir, os.path.basename(p))
        p = cand if os.path.exists(cand) else os.path.abspath(p)
    if not (p.endswith(".o") or p.endswith(".or")):
        continue
    if os.path.exists(p):
        objs.append(p)
    else:
        print(f"WARN: missing object from linkfiles.res: {p}", file=sys.stderr)

clean_objs = []
for idx, p in enumerate(objs):
    base = os.path.basename(p)
    if base.startswith("crt"):
        continue
    dst = os.path.join(clean_dir, f"{idx:03d}_{base}")
    shutil.copy2(p, dst)
    if base.endswith(".o"):
        subprocess.run(["strip", "-S", dst], check=False)
    clean_objs.append(dst)

with open(objs_out, "w", encoding="utf-8") as f:
    f.write("\n".join(clean_objs) + "\n")

tokens = []
for line in open(lr, "r", encoding="utf-8", errors="replace"):
    s = line.strip()
    if s and not s.startswith("#"):
        try:
            tokens.extend(shlex.split(s))
        except ValueError:
            tokens.extend(s.split())

frameworks, weak_frameworks, libs, libdirs = [], [], [], []
i = 0
while i < len(tokens):
    tok = tokens[i]
    if tok == "-framework" and i + 1 < len(tokens):
        fw = tokens[i + 1]
        if fw not in frameworks:
            frameworks.append(fw)
        i += 2
        continue
    if tok == "-weak_framework" and i + 1 < len(tokens):
        fw = tokens[i + 1]
        if fw not in weak_frameworks:
            weak_frameworks.append(fw)
        i += 2
        continue
    if tok.startswith("-L") and len(tok) > 2 and tok not in libdirs:
        libdirs.append(tok)
    elif tok.startswith("-l") and tok not in ("-lc", "-lSystem") and tok not in libs:
        libs.append(tok)
    i += 1

for fw in ("Cocoa", "Carbon", "CoreFoundation", "Foundation", "AppKit", "CoreGraphics", "ImageIO", "QuartzCore", "Security"):
    if fw not in frameworks:
        frameworks.append(fw)
if "UserNotifications" not in weak_frameworks:
    weak_frameworks.append("UserNotifications")
for lb in ("-lobjc", "-liconv"):
    if lb not in libs:
        libs.append(lb)

# Use CMake SHELL: prefix so repeated -framework / -weak_framework tokens are never deduplicated!
cmake_items = []
for fw in frameworks:
    cmake_items.append(f'"SHELL:-framework {fw}"')
for wfw in weak_frameworks:
    cmake_items.append(f'"SHELL:-weak_framework {wfw}"')
for lb in libs:
    cmake_items.append(f'"{lb}"')

with open(deps_out, "w", encoding="utf-8") as f:
    f.write("# Auto-generated by scripts/gen-static-lib-macos.sh\n")
    f.write("set(LAZCPP_STATIC_SYS_LIBS\n    " + "\n    ".join(cmake_items) + "\n)\n")
print(f"Collected {len(clean_objs)} Mach-O objects")
print("Frameworks:", " ".join(frameworks), "| Weak:", " ".join(weak_frameworks), "| Libs:", " ".join(libs))
PY

CLASSES_OUT="$BIN_DIR/static_reg_classes.txt"
EXTRA_OBJS="$OUT_DIR/extra_objs.list"
STUB_FPC_ARGS="$(python3 - "$FPC_CPU" "$GEN_DIR" "$OUT_DIR/fpc" ${VALID_FU[@]+"${VALID_FU[@]}"} <<'PY'
import json, sys
cpu, gen_dir, fpc_out = sys.argv[1:4]
fu = sys.argv[4:]
args = [f"-P{cpu}", "-Tdarwin", "-MObjFPC", "-Scghi", "-O2", "-CX", "-XX", "-vh-", "-vn-",
        f"-Fi{gen_dir}", f"-Fi{fpc_out}", *fu, "-dLCL", "-dLCLcocoa", "-dLAZ_USE_GENERATED_FEATURES", "-dLAZ_STATIC_LIB"]
print(json.dumps(args))
PY
)"
echo "=== [macOS ${ARCH} Cocoa static] Step 1b: Generate lazy registration stubs (B-21) ==="
python3 "$ROOT/scripts/gen-static-lazy-stubs.py" \
  --root "$ROOT" \
  --fpc fpc \
  --fpc-args "$STUB_FPC_ARGS" \
  --core-obj "$OUT_DIR/fpc/lazcpp.o" \
  --core-objs-file "$OUT_DIR/objs.list" \
  --features-inc "$GEN_DIR/laz_active_features.inc" \
  --work-dir "$OUT_DIR/lazy" \
  --obj-fmt macho \
  --ws cocoa \
  --out-classes "$CLASSES_OUT" \
  --out-extra-objs "$EXTRA_OBJS"

if [[ -f "$EXTRA_OBJS" ]]; then
  while IFS= read -r eo; do
    [[ -n "$eo" && -f "$eo" ]] || continue
    bn="$(basename "$eo")"
    dst="$OUT_DIR/clean/ext_${bn}"
    cp -f "$eo" "$dst"
    strip -S "$dst" || true
    echo "$dst" >> "$OUT_DIR/objs.list"
  done < "$EXTRA_OBJS"
fi

CLANG_ARCH="arm64"
[[ "$ARCH" == "x64" ]] && CLANG_ARCH="x86_64"
QUEUE_OBJ="$OUT_DIR/laz_static_reg_queue.o"
clang -arch "$CLANG_ARCH" -c -O2 -fPIC "$ROOT/src/laz_static_reg_queue.c" -o "$QUEUE_OBJ"
echo "$QUEUE_OBJ" >> "$OUT_DIR/objs.list"
EAGER_OBJ="$OUT_DIR/laz_static_eager_anchor.o"
clang -arch "$CLANG_ARCH" -c -O2 -fPIC "$ROOT/src/laz_static_eager_anchor.c" -o "$EAGER_OBJ"
echo "$EAGER_OBJ" >> "$OUT_DIR/objs.list"

rm -f "$ARCHIVE_OUT"
libtool -static -o "$ARCHIVE_OUT" -filelist "$OUT_DIR/objs.list"
laz_cocoa_fix_verify_artifact "$ARCHIVE_OUT"

# Sync into build/sdk if already assembled so consumers find lazcpp::sdk_static immediately
if [[ -d "$ROOT/build/sdk/macos-${ARCH}" ]]; then
  cp -f "$ARCHIVE_OUT" "$ROOT/build/sdk/macos-${ARCH}/liblazcpp_static.a"
  cp -f "$DEPS_OUT" "$ROOT/build/sdk/macos-${ARCH}/lazcpp_static_deps.cmake"
  [[ -f "$CLASSES_OUT" ]] && cp -f "$CLASSES_OUT" "$ROOT/build/sdk/macos-${ARCH}/static_reg_classes.txt"
fi

SIZE_MB=$(python3 -c "import os; print(f'{os.path.getsize(\"$ARCHIVE_OUT\")/(1024*1024):.2f}')")
echo "PASS: generated $ARCHIVE_OUT (${SIZE_MB} MB)"
