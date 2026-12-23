**English** | [简体中文](../LFM内嵌与绑定.md)

# Typed `.lfm` Binding & Embedding (`lfm2hpp` + `lazcpp_add_lfm`)

> Zero third-party Python dependencies (Python 3.8+ stdlib only). Generates **C++11–C++23** strongly-typed binding headers (`Ui<Form>.hpp`) from pure-text Lazarus `.lfm` files at build time, with optional embedding, `.cpp` splitting, custom obfuscation/decoder wrappers, and build-time byte transforms.

## 1. CMake Integration

```cmake
lazcpp_add_lfm(myapp
    LFM "${CMAKE_CURRENT_SOURCE_DIR}/forms/MainForm.lfm"
    # NAME UiMainForm              # optional; defaults to Ui<stem> (matches header filename)
    # NAMESPACE app::ui            # optional; supports nested namespaces a::b
    # OUTPUT_DIR <dir>             # optional; defaults to ${CMAKE_CURRENT_BINARY_DIR}/generated/<target>
    # NO_EMBED                     # emit bind() only without embedding .lfm payload
    # EMIT_CPP                     # split raw byte array into a standalone .cpp (compiled once)
    # STRICT_TYPES                 # fail on unmapped classes or case-insensitive duplicate names
    # CLASS_MAP custom_map.json    # extra mappings: {"TMyCtrl": {"type": "my::Ctrl", "include": "my_ctrl.hpp"}}
    # WRAP_INCLUDE xor_wrap.hpp    # extra #include for WRAP_CALL (repeatable)
    # WRAP_CALL MY_XOR_LFM         # wrap embedded payload with a user macro/function
    # WRAP_FORMAT raw              # bytes (default uint8_t[]) or raw (R"LAZ_LFM(...)LAZ_LFM" for constexpr obfuscators)
    # TRANSFORM_CMD "..."          # build-time stdin->stdout transform command (shell=False)
    # TRANSFORM_DEPENDS key.bin    # extra dependencies for TRANSFORM_CMD
)
```

Usage in C++:

```cpp
#include "UiMainForm.hpp"

UiMainForm ui;
std::vector<std::string> missing;
if (!ui.loadAndBind(form, &missing)) {
    return 1;
}
ui.btnStart.onClick([] { /* strongly typed ::laz::widgets::Button */ });
// Wrap the raw handle when you need hand-written ::laz::* convenience helpers:
::laz::StringGrid grid(ui.gridTags.raw());
```

## 2. Standalone CLI (Without CMake)

```bash
python3 scripts/lfm2hpp.py forms/ScadaStudio.lfm -o generated/UiScadaStudio.hpp
python3 scripts/lfm2hpp.py forms/MainForm.lfm -o generated/UiMainForm.hpp --emit-cpp generated/UiMainForm.cpp
python3 scripts/lfm2hpp.py forms/MainForm.lfm -o generated/UiMainForm.hpp --no-embed --emit-classes generated/MainForm.classes
```

## 3. Payload Wrapping & Build-Time Transforms (`--wrap-call` / `--transform-cmd`)

`lazcpp` does **not** bundle cryptography or DRM libraries. It only provides minimal hooks for ordinary anti-`strings` / anti-grep needs; projects requiring hardened defense can plug in custom code or modify the output freely.

- **Option A: `--wrap-format raw` + `constexpr` string obfuscator** (text `.lfm`, `<= 15360` B, UTF-8, no `\0`, no C++11/14 trigraphs):
  Omits `lfmBytes()` / `lfmData()` / `lfmSize()` and the 2-arg `Decoder` overload so plaintext is never duplicated in `.rdata`.

  ```cpp
  // xor_wrap.hpp (minimal compile-time XOR + RAII wiping buffer example)
  #pragma once
  #include <array>
  #include <cstddef>

  namespace my_obf {
  template <std::size_t N> struct XorStr {
      std::array<unsigned char, N> data{};
      constexpr XorStr(const char (&s)[N]) {
          for (std::size_t i = 0; i < N; ++i) data[i] = static_cast<unsigned char>(s[i] ^ 0x5Au);
      }
  };
  struct WipingBuf {
      unsigned char *ptr;
      std::size_t sz;
      WipingBuf(const unsigned char *enc, std::size_t n) : ptr(new unsigned char[n]), sz(n) {
          for (std::size_t i = 0; i < n; ++i) ptr[i] = static_cast<unsigned char>(enc[i] ^ 0x5Au);
      }
      ~WipingBuf() {
          volatile unsigned char *p = ptr;
          for (std::size_t i = 0; i < sz; ++i) p[i] = 0;
          delete[] ptr;
      }
      const void *data() const noexcept { return ptr; }
      std::size_t size() const noexcept { return sz; }
  };
  }
  #define MY_XOR_LFM(lit) ([]() -> my_obf::WipingBuf { \
      static constexpr my_obf::XorStr<sizeof(lit)> kEnc(lit); \
      return my_obf::WipingBuf(kEnc.data.data(), kEnc.data.size() - 1); \
  }())
  ```

- **Option B: `--wrap-format bytes` + `--transform-cmd`** (for large files, embedded images, or arbitrary binary transforms):
  `--transform-cmd` runs with `shell=False`, reading raw `.lfm` bytes from `stdin` and emitting transformed bytes on `stdout`. Generated code passes `const uint8_t (&)[N]` (or `(data, size)` with `--emit-cpp`) to `--wrap-call`.
- **Adapting `c_str()`-only libraries**: `--wrap-call` only needs `.data()` and `.size()`. If a third-party library returns a raw C string, add a 3-line adapter in your `--wrap-include` header:

  ```cpp
  #include <cstring>
  struct CStrView { const char *p; const void *data() const { return p; } std::size_t size() const { return std::strlen(p); } };
  #define MY_LFM_WRAP(s) CStrView{THIRD_PARTY_DECRYPT(s)}
  ```

## 4. Important Notes & Honest Boundaries

- **Preset coverage**: In default `lcl-all` SDK builds, `synedit.hpp` and `tachart.hpp` are empty placeholders; typed wrappers for `TSynEdit`, `TChart`, and `TPrintDialog` are generated only in `-Preset full` builds. Unmapped classes fall back to `::laz::Widget` (or fail under `--strict-types`).
- **`::laz::widgets::*` vs hand-written `::laz::*`**: Generated fields use `::laz::widgets::*` types (including only the needed category headers). Wrap `.raw()` when calling hand-written helpers like `::laz::StringGrid::cell()`.
- **`inline` sub-frame ownership**: Descendants inside a nested `inline SubFrame: TMyFrame` belong to `SubFrame` and are excluded from the root form's `bind()` (direct children of a root-level `inline MyFrame: TMyFrame` are bound normally).
- **Text `.lfm` only**: Binary `TPF0` is rejected. `--wrap-format raw` normalizes `\r\n` to `\n` per C++ translation phases; use `--wrap-format bytes` for byte-exact preservation.
- **Security boundary**: `--wrap-call` / `--transform-cmd` raise the bar against static `strings`/hex extraction only; plaintext `.lfm` necessarily exists transiently in memory when passed to `loadFromMemory`.
