#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
WS="${1:-qt5}"
if [[ $# -ge 2 && -n "${2}" ]]; then
  VERSION="$2"
elif [[ -f "$ROOT/VERSION" ]]; then
  VERSION="$(tr -d ' \r\n' < "$ROOT/VERSION")"
  if [[ -z "$VERSION" ]]; then
    echo "FAIL: $ROOT/VERSION is empty; pass version explicitly as 2nd argument." >&2
    exit 1
  fi
else
  echo "FAIL: $ROOT/VERSION not found; pass version explicitly as 2nd argument." >&2
  exit 1
fi
HOST_ARCH="$(uname -m)"
case "$HOST_ARCH" in
  aarch64|arm64) ARCH="arm64" ;;
  x86_64|amd64)  ARCH="x64" ;;
  *) echo "Unsupported Linux arch '$HOST_ARCH'" >&2; exit 2 ;;
esac

SO_SRC="$ROOT/build/bin/linux-${ARCH}-${WS}/liblazcpp.so"
if [[ ! -f "$SO_SRC" ]]; then
  echo "FAIL: $SO_SRC not found. Run 'bash scripts/build-linux.sh --ws $WS' first." >&2
  exit 1
fi

STAGE_NAME="lazcpp-v${VERSION}-linux-${ARCH}-${WS}"
STAGE_DIR="$ROOT/build/stage/$STAGE_NAME"
rm -rf "$STAGE_DIR"
mkdir -p "$STAGE_DIR/include" "$STAGE_DIR/linux-${ARCH}"

for h in lazcpp.h lazcpp.hpp lazcpp_embedded.hpp lazcpp_widgets.hpp lazcpp_inspect.hpp; do
  [[ -f "$ROOT/include/$h" ]] && cp -f "$ROOT/include/$h" "$STAGE_DIR/include/$h"
done
[[ -d "$ROOT/include/lazcpp" ]] && cp -rf "$ROOT/include/lazcpp" "$STAGE_DIR/include/"
cp -f "$ROOT/cmake/lazcppConfig.cmake" "$STAGE_DIR/lazcppConfig.cmake"
mkdir -p "$STAGE_DIR/scripts"
cp -f "$ROOT/scripts/lfm2hpp.py" "$STAGE_DIR/scripts/lfm2hpp.py"
cp -f "$SO_SRC" "$STAGE_DIR/linux-${ARCH}/liblazcpp.so"
EMB_SRC="$ROOT/build/bin/linux-${ARCH}-${WS}/liblazcpp_embedded.a"
[[ -f "$EMB_SRC" ]] && cp -f "$EMB_SRC" "$STAGE_DIR/linux-${ARCH}/liblazcpp_embedded.a"
STATIC_SRC="$ROOT/build/bin/linux-${ARCH}-${WS}/liblazcpp_static.a"
[[ -f "$STATIC_SRC" ]] && cp -f "$STATIC_SRC" "$STAGE_DIR/linux-${ARCH}/liblazcpp_static.a"
DEPS_SRC="$ROOT/build/bin/linux-${ARCH}-${WS}/lazcpp_static_deps.cmake"
[[ -f "$DEPS_SRC" ]] && cp -f "$DEPS_SRC" "$STAGE_DIR/linux-${ARCH}/lazcpp_static_deps.cmake"
CLS_SRC="$ROOT/build/bin/linux-${ARCH}-${WS}/static_reg_classes.txt"
[[ -f "$CLS_SRC" ]] && cp -f "$CLS_SRC" "$STAGE_DIR/linux-${ARCH}/static_reg_classes.txt"
cp -r "$ROOT/doc" "$STAGE_DIR/docs"
cp -r "$ROOT/examples" "$STAGE_DIR/examples"
[[ -d "$ROOT/3rd-party" ]] && cp -r "$ROOT/3rd-party" "$STAGE_DIR/3rd-party"
for f in README.md README.zh-CN.md AGENTS.md LICENSE COPYING.LGPL THIRD_PARTY_NOTICES.md; do
  [[ -f "$ROOT/$f" ]] && cp -f "$ROOT/$f" "$STAGE_DIR/$f"
done

ART_DIR="$ROOT/build/artifacts"
mkdir -p "$ART_DIR"
TAR_PATH="$ART_DIR/${STAGE_NAME}.tar.gz"
rm -f "$TAR_PATH" "$TAR_PATH.sha256"
tar -C "$ROOT/build/stage" -czf "$TAR_PATH" "$STAGE_NAME"
SHA="$(sha256sum "$TAR_PATH" | awk '{print $1}')"
printf "%s  %s\n" "$SHA" "$(basename "$TAR_PATH")" > "$TAR_PATH.sha256"

echo "PASS: packaged $TAR_PATH (SHA256=$SHA)"
