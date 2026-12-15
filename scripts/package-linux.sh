#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
WS="${1:-qt5}"
DEFAULT_VER="1.0.0"
[[ -f "$ROOT/VERSION" ]] && DEFAULT_VER="$(tr -d ' \r\n' < "$ROOT/VERSION")"
VERSION="${2:-$DEFAULT_VER}"

SO_SRC="$ROOT/build/bin/linux-x64-$WS/liblazcpp.so"
if [[ ! -f "$SO_SRC" ]]; then
  echo "FAIL: $SO_SRC not found. Run 'bash scripts/build-linux.sh --ws $WS' first." >&2
  exit 1
fi

STAGE_NAME="lazcpp-v${VERSION}-linux-x64-${WS}"
STAGE_DIR="$ROOT/build/stage/$STAGE_NAME"
rm -rf "$STAGE_DIR"
mkdir -p "$STAGE_DIR/include" "$STAGE_DIR/linux-x64"

for h in lazcpp.h lazcpp.hpp lazcpp_embedded.hpp lazcpp_widgets.hpp lazcpp_inspect.hpp; do
  [[ -f "$ROOT/include/$h" ]] && cp -f "$ROOT/include/$h" "$STAGE_DIR/include/$h"
done
cp -f "$ROOT/cmake/lazcppConfig.cmake" "$STAGE_DIR/lazcppConfig.cmake"
cp -f "$SO_SRC" "$STAGE_DIR/linux-x64/liblazcpp.so"
EMB_SRC="$ROOT/build/bin/linux-x64-$WS/liblazcpp_embedded.a"
[[ -f "$EMB_SRC" ]] && cp -f "$EMB_SRC" "$STAGE_DIR/linux-x64/liblazcpp_embedded.a"
cp -r "$ROOT/doc" "$STAGE_DIR/docs"
cp -r "$ROOT/examples" "$STAGE_DIR/examples"
[[ -d "$ROOT/3rd-party" ]] && cp -r "$ROOT/3rd-party" "$STAGE_DIR/3rd-party"
for f in README.md README.zh-CN.md AGENTS.md LICENSE COPYING.LGPL; do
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
