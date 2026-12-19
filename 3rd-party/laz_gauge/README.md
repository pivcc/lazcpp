# `laz_gauge` — `3rd-party/` 清单式自定义控件示范插件

`TLazLedGauge` 是一个独立编写的轻量级工业分段 LED 仪表条控件，用来示范如何在 `lazcpp` 中无需手写 C 导出包装接入第三方 Lazarus / Delphi 控件：

- **自定义枚举**：`TLazLedStyle = (lsFlat, lsRounded, lsSegmented)` -> 自动生成 `laz::enums::TLazLedStyle`；
- **Published 属性**：`MinValue`、`MaxValue`、`Position`、`WarnThreshold`、`BarColor`、`WarnColor`、`BackColor`、`BorderColor`、`ShowPercent`、`Style`；
- **自定义事件**：`OnThresholdReached` -> 自动生成 `onThresholdReached(std::function<void()>)`；
- **声明式 `public` 方法**：`peakValue()` 与 `resetPeak()`（在 `lazcpp_plugin.json` 中声明，自动并入 `laz_call_method` 与 `laz::widgets::LazLedGauge`）。

## C++17 调用示例

```cpp
#include "lazcpp_widgets.hpp"

auto gauge = panel.add<laz::widgets::LazLedGauge>().bounds(16, 16, 260, 28)
                 .style(laz::enums::TLazLedStyle::lsSegmented)
                 .minValue(0).maxValue(100)
                 .warnThreshold(80)
                 .showPercent(true);
gauge.onThresholdReached([&]() {
    // 当 Position 达到或超过 WarnThreshold 时自动触发
});
gauge.position(85);
int64_t peak = gauge.peakValue(); // 85
gauge.resetPeak();
```

## 纯文本 `.lfm` 示例

```pascal
  object TempGauge: TLazLedGauge
    Left = 16
    Top = 16
    Width = 260
    Height = 28
    MinValue = 0
    MaxValue = 100
    Position = 72
    WarnThreshold = 80
    Style = lsSegmented
    ShowPercent = True
  end
```
