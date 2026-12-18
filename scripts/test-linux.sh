#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
WS="${1:-gtk2}"
HOST_ARCH="$(uname -m)"
case "$HOST_ARCH" in
  aarch64|arm64) ARCH="arm64" ;;
  x86_64|amd64)  ARCH="x64" ;;
  *) echo "Unsupported Linux arch '$HOST_ARCH'" >&2; exit 2 ;;
esac
OUT_DIR="$ROOT/build/linux-test/$WS"
mkdir -p "$OUT_DIR"

echo "=== [1/4] Building liblazcpp.so ($ARCH / $WS) ==="
bash "$ROOT/scripts/build-linux.sh" --ws "$WS" --preset lcl-all

SO_PATH="$ROOT/build/sdk/linux-${ARCH}/liblazcpp.so"
EMB_LIB="$ROOT/build/sdk/linux-${ARCH}/liblazcpp_embedded.a"
TEST_DYN="$OUT_DIR/test_lazcpp_dyn"
TEST_LNK="$OUT_DIR/test_lazcpp_lnk"
STRESS_LNK="$OUT_DIR/test_stress_lnk"
EMB_ISOLATED="$OUT_DIR/embedded_isolated"
mkdir -p "$EMB_ISOLATED"
TEST_EMB="$EMB_ISOLATED/test_lazcpp_emb"
STRESS_EMB="$EMB_ISOLATED/test_stress_emb"

echo "=== [2/4] Compiling C++17 test, stress & embedded single-binary suites ($WS) ==="
g++ -std=c++17 -O2 -Wall -Wextra -I"$ROOT/include" \
  "$ROOT/tests/test_lazcpp.cpp" -o "$TEST_DYN" -ldl -lpthread

g++ -std=c++17 -O2 -Wall -Wextra -DLAZCPP_USE_IMPORT_LIB -I"$ROOT/include" \
  "$ROOT/tests/test_lazcpp.cpp" "$SO_PATH" -Wl,-rpath,"$(dirname "$SO_PATH")" -o "$TEST_LNK" -ldl -lpthread

g++ -std=c++17 -O2 -Wall -Wextra -DLAZCPP_USE_IMPORT_LIB -I"$ROOT/include" \
  "$ROOT/tests/test_stress.cpp" "$SO_PATH" -Wl,-rpath,"$(dirname "$SO_PATH")" -o "$STRESS_LNK" -ldl -lpthread

g++ -std=c++17 -O2 -Wall -Wextra -DLAZCPP_USE_EMBEDDED -I"$ROOT/include" \
  "$ROOT/tests/test_lazcpp.cpp" "$EMB_LIB" -o "$TEST_EMB" -ldl -lpthread

g++ -std=c++17 -O2 -Wall -Wextra -DLAZCPP_USE_EMBEDDED -I"$ROOT/include" \
  "$ROOT/tests/test_stress.cpp" "$EMB_LIB" -o "$STRESS_EMB" -ldl -lpthread

RUN_XVFB=(env -u WAYLAND_DISPLAY GDK_BACKEND=x11 QT_QPA_PLATFORM=xcb xvfb-run -a -s "-screen 0 1920x1080x24")

echo "=== [3/4] Running C++17 functional, stress & embedded single-binary suites under Xvfb ($WS) ==="
"${RUN_XVFB[@]}" "$TEST_DYN" "$SO_PATH"
"${RUN_XVFB[@]}" "$TEST_LNK"
"${RUN_XVFB[@]}" "$STRESS_LNK"
echo "--- Embedded single-binary (auto/memfd mode, zero .so beside binary) ---"
(cd "$EMB_ISOLATED" && "${RUN_XVFB[@]}" "$TEST_EMB")
(cd "$EMB_ISOLATED" && "${RUN_XVFB[@]}" "$STRESS_EMB")
echo "--- Embedded single-binary (forced disk cache mode) ---"
(cd "$EMB_ISOLATED" && LAZCPP_EMBED_MODE=disk LAZCPP_EMBED_CACHE_DIR="$OUT_DIR/embed-cache" "${RUN_XVFB[@]}" "$TEST_EMB")

echo "=== [4/4] Building & inspecting workbench + scada-studio under Xvfb ($WS) ==="
WB_BUILD="$OUT_DIR/workbench"
SC_BUILD="$OUT_DIR/scada-studio"
cmake -S "$ROOT/examples/workbench" -B "$WB_BUILD" -G Ninja -DCMAKE_BUILD_TYPE=Release
cmake --build "$WB_BUILD"
cmake -S "$ROOT/examples/scada-studio" -B "$SC_BUILD" -G Ninja -DCMAKE_BUILD_TYPE=Release
cmake --build "$SC_BUILD"

if ! "${RUN_XVFB[@]}" "$WB_BUILD/lazcpp_workbench" --inspect "$OUT_DIR/workbench.png"; then
  if command -v gdb >/dev/null 2>&1; then
    "${RUN_XVFB[@]}" gdb -batch -ex "run --inspect $OUT_DIR/workbench.png" -ex "bt 20" "$WB_BUILD/lazcpp_workbench" || true
  fi
  exit 1
fi
"${RUN_XVFB[@]}" "$WB_BUILD/lazcpp_workbench" --dark --inspect "$OUT_DIR/workbench_dark.png"
"${RUN_XVFB[@]}" "$SC_BUILD/lazcpp_scada_studio" --lfm "$ROOT/examples/scada-studio/forms/ScadaStudio.lfm" --inspect "$OUT_DIR/scada"

echo "PASS: all Linux ($WS) tests and visual captures completed -> $OUT_DIR"
