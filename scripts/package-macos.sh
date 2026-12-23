#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
ARCH="${1:-}"
if [[ -z "$ARCH" ]]; then
  case "$(uname -m)" in
    arm64|aarch64) ARCH="arm64" ;;
    x86_64|amd64)  ARCH="x64" ;;
    *) echo "Unsupported macOS arch '$(uname -m)'" >&2; exit 2 ;;
  esac
fi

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

DYLIB_SRC="$ROOT/build/bin/macos-${ARCH}-cocoa/liblazcpp.dylib"
if [[ ! -f "$DYLIB_SRC" ]]; then
  echo "FAIL: $DYLIB_SRC not found. Run 'bash scripts/build-macos.sh --arch $ARCH' first." >&2
  exit 1
fi

STAGE_NAME="lazcpp-v${VERSION}-macos-${ARCH}-cocoa"
STAGE_DIR="$ROOT/build/stage/$STAGE_NAME"
rm -rf "$STAGE_DIR"
mkdir -p "$STAGE_DIR/include" "$STAGE_DIR/macos-${ARCH}"

for h in lazcpp.h lazcpp.hpp lazcpp_embedded.hpp lazcpp_widgets.hpp lazcpp_inspect.hpp; do
  [[ -f "$ROOT/include/$h" ]] && cp -f "$ROOT/include/$h" "$STAGE_DIR/include/$h"
done
[[ -d "$ROOT/include/lazcpp" ]] && cp -rf "$ROOT/include/lazcpp" "$STAGE_DIR/include/"
cp -f "$ROOT/cmake/lazcppConfig.cmake" "$STAGE_DIR/lazcppConfig.cmake"
mkdir -p "$STAGE_DIR/scripts"
cp -f "$ROOT/scripts/lfm2hpp.py" "$STAGE_DIR/scripts/lfm2hpp.py"
cp -f "$DYLIB_SRC" "$STAGE_DIR/macos-${ARCH}/liblazcpp.dylib"
EMB_SRC="$ROOT/build/bin/macos-${ARCH}-cocoa/liblazcpp_embedded.a"
[[ -f "$EMB_SRC" ]] && cp -f "$EMB_SRC" "$STAGE_DIR/macos-${ARCH}/liblazcpp_embedded.a"
STATIC_SRC="$ROOT/build/bin/macos-${ARCH}-cocoa/liblazcpp_static.a"
[[ -f "$STATIC_SRC" ]] && cp -f "$STATIC_SRC" "$STAGE_DIR/macos-${ARCH}/liblazcpp_static.a"
DEPS_SRC="$ROOT/build/bin/macos-${ARCH}-cocoa/lazcpp_static_deps.cmake"
[[ -f "$DEPS_SRC" ]] && cp -f "$DEPS_SRC" "$STAGE_DIR/macos-${ARCH}/lazcpp_static_deps.cmake"
CLS_SRC="$ROOT/build/bin/macos-${ARCH}-cocoa/static_reg_classes.txt"
[[ -f "$CLS_SRC" ]] && cp -f "$CLS_SRC" "$STAGE_DIR/macos-${ARCH}/static_reg_classes.txt"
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
SHA="$(shasum -a 256 "$TAR_PATH" | awk '{print $1}')"
printf "%s  %s\n" "$SHA" "$(basename "$TAR_PATH")" > "$TAR_PATH.sha256"

echo "PASS: packaged $TAR_PATH (SHA256=$SHA)"
