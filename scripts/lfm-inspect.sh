#!/usr/bin/env bash
set -euo pipefail

# Zero-recompile .lfm inspector for Linux & macOS (cross-platform counterpart to scripts/lfm-inspect.ps1).
# Usage: bash scripts/lfm-inspect.sh <file.lfm> [out_dir] [--rebuild]

if [[ $# -lt 1 || "$1" == "-h" || "$1" == "--help" ]]; then
  echo "Usage: $0 <file.lfm> [out_dir] [--rebuild]" >&2
  exit 1
fi

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
LFM_PATH="$1"
shift

OUT_DIR=""
REBUILD=0
while [[ $# -gt 0 ]]; do
  case "$1" in
    --rebuild) REBUILD=1 ;;
    *)
      if [[ -z "$OUT_DIR" ]]; then
        OUT_DIR="$1"
      else
        echo "Unknown argument: $1" >&2
        exit 2
      fi
      ;;
  esac
  shift
done

if [[ ! -f "$LFM_PATH" ]]; then
  echo "ERROR: LFM file not found: $LFM_PATH" >&2
  exit 1
fi
RESOLVED_LFM="$(cd "$(dirname "$LFM_PATH")" && pwd)/$(basename "$LFM_PATH")"

if [[ -z "$OUT_DIR" ]]; then
  OUT_DIR="$ROOT/build/lfm-inspect"
elif [[ "$OUT_DIR" != /* ]]; then
  OUT_DIR="$ROOT/$OUT_DIR"
fi

if [[ ! -f "$ROOT/build/sdk/lazcppConfig.cmake" ]]; then
  echo "ERROR: SDK not built yet. Run scripts/build-linux.sh or scripts/build-macos.sh first." >&2
  exit 1
fi

STUDIO_BUILD="$ROOT/build/scada-studio"
STUDIO_EXE="$STUDIO_BUILD/lazcpp_scada_studio"
OS_NAME="$(uname -s)"
ARCH_RAW="$(uname -m)"
if [[ "$ARCH_RAW" == "aarch64" || "$ARCH_RAW" == "arm64" ]]; then
  ARCH="arm64"
else
  ARCH="x64"
fi

if [[ "$REBUILD" -eq 1 || ! -x "$STUDIO_EXE" ]]; then
  echo "Building scada-studio inspector..."
  GEN_ARGS=()
  if command -v ninja >/dev/null 2>&1; then
    GEN_ARGS=(-G Ninja)
  fi
  cmake -S "$ROOT/examples/scada-studio" -B "$STUDIO_BUILD" ${GEN_ARGS[@]+"${GEN_ARGS[@]}"} \
    -DCMAKE_BUILD_TYPE=Release \
    -DCMAKE_PREFIX_PATH="$ROOT/build/sdk"
  cmake --build "$STUDIO_BUILD"
else
  if [[ "$OS_NAME" == "Darwin" ]]; then
    LATEST_LIB="$ROOT/build/sdk/macos-${ARCH}/liblazcpp.dylib"
    if [[ -f "$LATEST_LIB" ]]; then
      cp -f "$LATEST_LIB" "$STUDIO_BUILD/liblazcpp.dylib"
    fi
  else
    LATEST_LIB="$ROOT/build/sdk/linux-${ARCH}/liblazcpp.so"
    if [[ -f "$LATEST_LIB" ]]; then
      cp -f "$LATEST_LIB" "$STUDIO_BUILD/liblazcpp.so"
    fi
  fi
fi

mkdir -p "$OUT_DIR"

if [[ "$OS_NAME" == "Darwin" ]]; then
  exec "$STUDIO_EXE" --lfm "$RESOLVED_LFM" --inspect "$OUT_DIR"
elif [[ -z "${DISPLAY:-}" || -n "${WAYLAND_DISPLAY:-}" ]]; then
  if command -v xvfb-run >/dev/null 2>&1; then
    exec env -u WAYLAND_DISPLAY GDK_BACKEND=x11 QT_QPA_PLATFORM=xcb \
      xvfb-run -a -s "-screen 0 1920x1080x24 -dpi 96" \
      "$STUDIO_EXE" --lfm "$RESOLVED_LFM" --inspect "$OUT_DIR"
  elif [[ -n "${DISPLAY:-}" ]]; then
    exec env -u WAYLAND_DISPLAY GDK_BACKEND=x11 QT_QPA_PLATFORM=xcb \
      "$STUDIO_EXE" --lfm "$RESOLVED_LFM" --inspect "$OUT_DIR"
  else
    echo "ERROR: No DISPLAY set and xvfb-run not installed." >&2
    exit 1
  fi
else
  exec env -u WAYLAND_DISPLAY GDK_BACKEND=x11 QT_QPA_PLATFORM=xcb \
    "$STUDIO_EXE" --lfm "$RESOLVED_LFM" --inspect "$OUT_DIR"
fi
