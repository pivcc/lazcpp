[English](en/lfm-embedding.md) | **简体中文**

# `.lfm` 强类型绑定与内嵌（`lfm2hpp` + `lazcpp_add_lfm`）

> 零第三方依赖（Python 3.8+ 标准库）。从 Lazarus 纯文本 `.lfm` 在构建期生成 **C++11–C++23** 强类型绑定头（`Ui<Form>.hpp`），可选内嵌 `.lfm` 数据、拆分 `.cpp`、挂载自定义混淆/加密包装器或构建期字节变换命令。

## 1. CMake 一键接入

```cmake
lazcpp_add_lfm(myapp
    LFM "${CMAKE_CURRENT_SOURCE_DIR}/forms/MainForm.lfm"
    # NAME UiMainForm              # 可选；默认 Ui<文件名无扩展名>（头文件与结构体同名）
    # NAMESPACE app::ui            # 可选；支持嵌套命名空间 a::b
    # OUTPUT_DIR <dir>             # 可选；默认 ${CMAKE_CURRENT_BINARY_DIR}/generated/<target>
    # NO_EMBED                     # 仅生成 bind()，不内嵌 .lfm 数据
    # EMIT_CPP                     # 将大 .lfm（如含图片）的字节数组拆到独立 .cpp（单次编译）
    # STRICT_TYPES                 # 未映射类或大小写重名时直接报错
    # CLASS_MAP custom_map.json    # 额外第三方控件映射 {"TMyCtrl": {"type": "my::Ctrl", "include": "my_ctrl.hpp"}}
    # WRAP_INCLUDE xor_wrap.hpp    # 配合 WRAP_CALL 使用的头文件（可重复传入）
    # WRAP_CALL MY_XOR_LFM         # 用自定义宏/函数包裹内嵌 .lfm 数据
    # WRAP_FORMAT raw              # bytes（默认 uint8_t[]）或 raw（R"LAZ_LFM(...)LAZ_LFM"，供 constexpr 字符串混淆器使用）
    # TRANSFORM_CMD "..."          # 构建期 stdin->stdout 预处理命令（shell=False）
    # TRANSFORM_DEPENDS key.bin    # TRANSFORM_CMD 依赖的额外文件
)
```

C++ 使用：

```cpp
#include "UiMainForm.hpp"

UiMainForm ui;
std::vector<std::string> missing;
if (!ui.loadAndBind(form, &missing)) {
    return 1;
}
ui.btnStart.onClick([] { /* 强类型 ::laz::widgets::Button */ });
// 需要手写便捷封装方法（如 StringGrid::cell()）时直接包原始句柄：
::laz::StringGrid grid(ui.gridTags.raw());
```

## 2. 命令行直接调用（不依赖 CMake）

```bash
python3 scripts/lfm2hpp.py forms/ScadaStudio.lfm -o generated/UiScadaStudio.hpp
python3 scripts/lfm2hpp.py forms/MainForm.lfm -o generated/UiMainForm.hpp --emit-cpp generated/UiMainForm.cpp
python3 scripts/lfm2hpp.py forms/MainForm.lfm -o generated/UiMainForm.hpp --no-embed --emit-classes generated/MainForm.classes
```

## 3. 内嵌防检索与构建期变换（`--wrap-call` / `--transform-cmd`）

`lazcpp` 不内置加密或 DRM 库，仅提供最小包装/变换钩子满足常规防 `strings`/十六进制搜索需求（有严格防逆向需求时请自行定制）。

- **方式 A：`--wrap-format raw` + `constexpr` 字符串混淆器**（纯文本 `.lfm`、`<= 15360` B、UTF-8、无 `\0`、无 C++11/14 三字母词）：
  自动省略 `lfmBytes()` / `lfmData()` / `lfmSize()` 和 2 参 `Decoder` 重载，避免明文在 `.rdata` 重复出现。

  ```cpp
  // xor_wrap.hpp（示例：编译期 XOR + 析构清零缓冲）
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

- **方式 B：`--wrap-format bytes` + `--transform-cmd`**（适用于大文件、含二进制图片或任意字节变换）：
  `--transform-cmd` 以 `shell=False` 从 `stdin` 读取 `.lfm` 原始字节并输出变换后字节到 `stdout`；生成代码将 `const uint8_t (&)[N]`（若启用 `--emit-cpp` 则为 `(data, size)`）传给 `--wrap-call`。
- **返回值适配**：`--wrap-call` 返回对象只需提供 `.data()` 与 `.size()`。若第三方混淆库只返回 `c_str()`，可在 `--wrap-include` 头里写 3 行适配宏：

  ```cpp
  #include <cstring>
  struct CStrView { const char *p; const void *data() const { return p; } std::size_t size() const { return std::strlen(p); } };
  #define MY_LFM_WRAP(s) CStrView{THIRD_PARTY_DECRYPT(s)}
  ```

## 4. 重要边界与注意事项

- **预设与控件映射**：默认 `lcl-all` SDK 中 `synedit.hpp` / `tachart.hpp` 为空占位头（`TSynEdit`、`TChart`、`TPrintDialog` 完整强类型封装仅在 `-Preset full` 构建生成）；未映射类默认回退为 `::laz::Widget`（传 `--strict-types` 可改为硬报错）。
- **`laz::widgets::*` 与手写 `laz::*` 区别**：生成字段使用 `::laz::widgets::*` 类型（按需 `#include` 对应分类头）；若需手写 `::laz::StringGrid` / `::laz::TreeView` / `::laz::ListView` 等便捷方法，直接传 `.raw()` 构造。
- **`inline` 子 Frame 归属**：`inline SubFrame: TMyFrame` 内部子控件由 `SubFrame` 拥有，不出现在根窗体 `bind()` 中（但根级 `inline MyFrame: TMyFrame` 的直接子控件会正常绑定）。
- **不支持二进制 `TPF0`**：`lfm2hpp.py` 仅处理纯文本 `.lfm`；`--wrap-format raw` 遇 `\r\n` 会按 C++ 翻译阶段规范化为 `\n`（需逐字节一致请用 `--wrap-format bytes`）。
- **安全边界**：`--wrap-call` / `--transform-cmd` 仅提高静态扫描与常规提取门槛；运行期传入 `loadFromMemory` 时内存中必然出现明文 `.lfm`。
