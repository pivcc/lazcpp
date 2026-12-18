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

OUT_DIR="$ROOT/build/macos-test/$ARCH"
mkdir -p "$OUT_DIR"

echo "=== [1/4] Building liblazcpp.dylib (macos-$ARCH / cocoa) ==="
bash "$ROOT/scripts/build-macos.sh" --arch "$ARCH" --preset lcl-all

DYLIB_PATH="$ROOT/build/sdk/macos-${ARCH}/liblazcpp.dylib"
EMB_LIB="$ROOT/build/sdk/macos-${ARCH}/liblazcpp_embedded.a"
TEST_DYN="$OUT_DIR/test_lazcpp_dyn"
TEST_LNK="$OUT_DIR/test_lazcpp_lnk"
STRESS_LNK="$OUT_DIR/test_stress_lnk"
EMB_ISOLATED="$OUT_DIR/embedded_isolated"
mkdir -p "$EMB_ISOLATED"
TEST_EMB="$EMB_ISOLATED/test_lazcpp_emb"
STRESS_EMB="$EMB_ISOLATED/test_stress_emb"

echo "=== [2/4] Compiling C++17 test, stress & embedded single-binary suites (macos-$ARCH) ==="
clang++ -std=c++17 -O2 -Wall -Wextra -I"$ROOT/include" \
  "$ROOT/tests/test_lazcpp.cpp" -o "$TEST_DYN" -ldl -lpthread

clang++ -std=c++17 -O2 -Wall -Wextra -DLAZCPP_USE_IMPORT_LIB -I"$ROOT/include" \
  "$ROOT/tests/test_lazcpp.cpp" "$DYLIB_PATH" -Wl,-rpath,"$(dirname "$DYLIB_PATH")" -o "$TEST_LNK" -ldl -lpthread

clang++ -std=c++17 -O2 -Wall -Wextra -DLAZCPP_USE_IMPORT_LIB -I"$ROOT/include" \
  "$ROOT/tests/test_stress.cpp" "$DYLIB_PATH" -Wl,-rpath,"$(dirname "$DYLIB_PATH")" -o "$STRESS_LNK" -ldl -lpthread

clang++ -std=c++17 -O2 -Wall -Wextra -DLAZCPP_USE_EMBEDDED -I"$ROOT/include" \
  "$ROOT/tests/test_lazcpp.cpp" "$EMB_LIB" -o "$TEST_EMB" -ldl -lpthread

clang++ -std=c++17 -O2 -Wall -Wextra -DLAZCPP_USE_EMBEDDED -I"$ROOT/include" \
  "$ROOT/tests/test_stress.cpp" "$EMB_LIB" -o "$STRESS_EMB" -ldl -lpthread

echo "=== [3/4] Running C++17 functional, stress & embedded single-binary suites (macos-$ARCH) ==="
"$TEST_DYN" "$DYLIB_PATH"
"$TEST_LNK"
"$STRESS_LNK"
echo "--- Embedded single-binary (zero .dylib beside binary) ---"
(cd "$EMB_ISOLATED" && LAZCPP_EMBED_CACHE_DIR="$OUT_DIR/embed-cache" "$TEST_EMB")
(cd "$EMB_ISOLATED" && LAZCPP_EMBED_CACHE_DIR="$OUT_DIR/embed-cache" "$STRESS_EMB")

echo "=== [4/4] Building & inspecting workbench, single-exe & scada-studio (macos-$ARCH) ==="
WB_BUILD="$OUT_DIR/workbench"
SE_BUILD="$OUT_DIR/single-exe"
SC_BUILD="$OUT_DIR/scada-studio"
cmake -S "$ROOT/examples/workbench" -B "$WB_BUILD" -DCMAKE_BUILD_TYPE=Release
cmake --build "$WB_BUILD"
cmake -S "$ROOT/examples/single-exe" -B "$SE_BUILD" -DCMAKE_BUILD_TYPE=Release
cmake --build "$SE_BUILD"
test ! -e "$SE_BUILD/liblazcpp.dylib"
cmake -S "$ROOT/examples/scada-studio" -B "$SC_BUILD" -DCMAKE_BUILD_TYPE=Release
cmake --build "$SC_BUILD"

# Always validate zero-issue layout; best-effort PNG capture (headless macOS runners may restrict Screen Recording TCC).
"$WB_BUILD/lazcpp_workbench" --inspect "$OUT_DIR/workbench.png" || "$WB_BUILD/lazcpp_workbench" --inspect
"$WB_BUILD/lazcpp_workbench" --dark --inspect "$OUT_DIR/workbench_dark.png" || "$WB_BUILD/lazcpp_workbench" --dark --inspect
"$SE_BUILD/lazcpp_single_exe" --inspect "$OUT_DIR/single-exe.png" || "$SE_BUILD/lazcpp_single_exe" --inspect
"$SC_BUILD/lazcpp_scada_studio" --lfm "$ROOT/examples/scada-studio/forms/ScadaStudio.lfm" --inspect "$OUT_DIR/scada" || \
  "$SC_BUILD/lazcpp_scada_studio" --lfm "$ROOT/examples/scada-studio/forms/ScadaStudio.lfm" --inspect

echo "PASS: all macOS ($ARCH / cocoa) tests and layout inspections completed -> $OUT_DIR"
