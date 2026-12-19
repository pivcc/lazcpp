# lazcpp 纯文本 `.lfm` 超复杂 SCADA 控制中心样板（`scada-studio`）

单一纯文本 [forms/ScadaStudio.lfm](forms/ScadaStudio.lfm) 定义 145 个真实命名组件、5 个完整业务标签页、6 条分割条与 4 栏状态栏；[main.cpp](main.cpp) 零控件创建代码、零像素坐标代码，全部通过 `form.loadFromFile(...)` + `form.find<T>("Name")` 绑定业务逻辑。

一键零重编体检与逐页高清截图：

```powershell
# Windows
pwsh -NoProfile -File scripts\lfm-inspect.ps1 examples\scada-studio\forms\ScadaStudio.lfm build\lfm-inspect
```

```bash
# Linux / macOS
bash scripts/lfm-inspect.sh examples/scada-studio/forms/ScadaStudio.lfm build/lfm-inspect
```
