#!/usr/bin/env bash
set -euo pipefail

LIB_PATH="${1:?Usage: $0 <liblazcpp.so|liblazcpp.dylib> <ws:qt5|qt6|gtk2|gtk3|cocoa> [out_lib.a]}"
WS="${2:-qt5}"
OUT_LIB="${3:-$(dirname "$LIB_PATH")/liblazcpp_embedded.a}"
OS_NAME="$(uname -s)"

WORK_DIR="$(mktemp -d)"
trap 'rm -rf "$WORK_DIR"' EXIT

EXTRA_NAME=""
EXTRA_LIB=""
PRIMARY_NAME="liblazcpp.so"
if [[ "$OS_NAME" == "Darwin" ]]; then
  PRIMARY_NAME="liblazcpp.dylib"
elif [[ "$WS" == "qt5" ]]; then
  # Bundle libQt5Pas.so.1 so target Linux hosts do NOT need libqt5pas installed!
  EXTRA_NAME="libQt5Pas.so.1"
  QTPAS="$(ldconfig -p 2>/dev/null | awk '/libQt5Pas\.so\.1 / {print $NF; exit}' || true)"
  if [[ -z "$QTPAS" ]]; then
    for cand in /usr/lib64/libQt5Pas.so.1 /usr/lib/x86_64-linux-gnu/libQt5Pas.so.1 /usr/lib/aarch64-linux-gnu/libQt5Pas.so.1 /usr/lib/libQt5Pas.so.1 /usr/local/lib64/libQt5Pas.so.1 /usr/local/lib/libQt5Pas.so.1; do
      if [[ -f "$cand" ]]; then QTPAS="$cand"; break; fi
    done
  fi
  if [[ -n "$QTPAS" && -f "$QTPAS" ]]; then
    EXTRA_LIB="$QTPAS"
  else
    echo "FAIL: libQt5Pas.so.1 not found; cannot build self-contained Qt5 embedded library." >&2
    exit 1
  fi
elif [[ "$WS" == "qt6" ]]; then
  # Bundle libQt6Pas.so.6 so target Linux hosts do NOT need libqt6pas installed!
  EXTRA_NAME="libQt6Pas.so.6"
  QTPAS="$(ldconfig -p 2>/dev/null | awk '/libQt6Pas\.so\.6 / {print $NF; exit}' || true)"
  if [[ -z "$QTPAS" ]]; then
    for cand in /usr/lib64/libQt6Pas.so.6 /usr/lib/x86_64-linux-gnu/libQt6Pas.so.6 /usr/lib/aarch64-linux-gnu/libQt6Pas.so.6 /usr/lib/libQt6Pas.so.6 /usr/local/lib64/libQt6Pas.so.6 /usr/local/lib/libQt6Pas.so.6; do
      if [[ -f "$cand" ]]; then QTPAS="$cand"; break; fi
    done
  fi
  if [[ -n "$QTPAS" && -f "$QTPAS" ]]; then
    EXTRA_LIB="$QTPAS"
  else
    echo "FAIL: libQt6Pas.so.6 not found; cannot build self-contained Qt6 embedded library." >&2
    exit 1
  fi
fi

PAYLOAD_BIN="$WORK_DIR/payload.lazemb"
META="$(python3 - "$LIB_PATH" "$PRIMARY_NAME" "$EXTRA_NAME" "$EXTRA_LIB" "$PAYLOAD_BIN" <<'PY'
import hashlib, os, struct, sys, zlib

lib_path, primary_name, extra_name, extra_lib, out_path = sys.argv[1:6]
entries = []
if extra_name and extra_lib and os.path.isfile(extra_lib):
    entries.append((extra_name, extra_lib, 0x0002 | 0x0004)) # PRELOAD | DEFLATE
entries.append((primary_name, lib_path, 0x0001 | 0x0004))    # PRIMARY | DEFLATE

hasher = hashlib.sha256()
packed = []
raw_total = 0
for name, path, flags in entries:
    raw = open(path, "rb").read()
    raw_total += len(raw)
    hasher.update(name.encode("utf-8"))
    hasher.update(raw)
    crc = zlib.crc32(raw) & 0xFFFFFFFF
    co = zlib.compressobj(level=9, method=zlib.DEFLATED, wbits=-15)
    comp = co.compress(raw) + co.flush()
    packed.append((name.encode("utf-8"), flags, len(raw), len(comp), crc, comp))

tag_hex = hasher.hexdigest()[:16].encode("ascii")
with open(out_path, "wb") as f:
    f.write(b"LAZEMB01")
    f.write(struct.pack("<I", len(packed)))
    f.write(tag_hex)
    for name_b, flags, raw_sz, comp_sz, crc, comp in packed:
        f.write(struct.pack("<HHIII", len(name_b), flags, raw_sz, comp_sz, crc))
        f.write(name_b)
        f.write(comp)

names = "+".join(p[0].decode() for p in packed)
print(f"{names}|{raw_total/(1024*1024):.2f}|{os.path.getsize(out_path)/(1024*1024):.2f}|{tag_hex.decode()}")
PY
)"

ASM_FILE="$WORK_DIR/payload.S"
OBJ_FILE="$WORK_DIR/lazcpp_embedded_payload.o"
if [[ "$OS_NAME" == "Darwin" ]]; then
  cat > "$ASM_FILE" <<EOF
.section __DATA,__const
.globl _lazcpp_embed_payload_start
.globl _lazcpp_embed_payload_end
.p2align 4
_lazcpp_embed_payload_start:
    .incbin "$PAYLOAD_BIN"
_lazcpp_embed_payload_end:
EOF
  MAC_ARCH="$(lipo -archs "$LIB_PATH" 2>/dev/null | awk '{print $1}' || true)"
  if [[ -n "$MAC_ARCH" ]]; then
    cc -arch "$MAC_ARCH" -c "$ASM_FILE" -o "$OBJ_FILE"
  else
    cc -c "$ASM_FILE" -o "$OBJ_FILE"
  fi
else
  cat > "$ASM_FILE" <<EOF
.section .rodata
.global lazcpp_embed_payload_start
.global lazcpp_embed_payload_end
.balign 16
lazcpp_embed_payload_start:
    .incbin "$PAYLOAD_BIN"
lazcpp_embed_payload_end:
.section .note.GNU-stack,"",@progbits
EOF
  cc -c "$ASM_FILE" -o "$OBJ_FILE"
fi

rm -f "$OUT_LIB"
ar rcs "$OUT_LIB" "$OBJ_FILE"

IFS='|' read -r NAMES RAW_MB COMP_MB TAG_HEX <<< "$META"
echo "PASS: generated ${OS_NAME} ($WS) embedded static library [$NAMES] (${RAW_MB} MB -> ${COMP_MB} MB .a, tag=${TAG_HEX}) -> $OUT_LIB"
