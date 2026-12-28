# AM SYNC · FPGA 调幅解调与 TFT 示波器

野火征途 Pro，EP4CE10F17C8，50 MHz 系统时钟，J26 AD9280 / AD9708 模块，480×272 RGB565 触摸屏。

## 编译与操作

用 Quartus Prime Lite 25.1 打开根目录的 `iq_am.qpf`，或在工程根目录运行 `quartus_sh --flow compile iq_am`。通过 JTAG 加载 `output_files/iq_am.sof` 可临时试用。仓库只保存源码和工程文件，不含板上 Flash 备份。

默认演示信号为 60 kHz 载波、375 Hz 三角波、80% 调制度。按住 KEY4，按下并松开系统复位，再松开 KEY4，进入 EXT ADC。单独复位回到 DEMO AM。

| 操作 | TFT 和 DAC 数据 |
|---|---|
| 默认 | 去直流包络 |
| KEY1 / KEY2 | I / Q 分量 |
| KEY3 | 包络 |
| KEY4 | 原始输入码 |

再按相同键回到默认模式。KEY4 后点 TIME 可切到 500 µs/格观察包络。HOLD 只冻结显示。内部演示按载波和包络的共同相位触发，外部 ADC 根据每周期峰值和载波上升沿触发。外部信号过弱或缺少包络时，显示会退回普通边沿或自动采集。

## 仿真

在工程根目录配置好 Questa 命令行环境后，运行 `./sim/run.ps1` 检查解调、显示和交互。以下命令单独验证本版触发逻辑，首次运行前需要创建 work 库。

```powershell
if (!(Test-Path work)) { vlib work }
vlog -sv rtl/*.v rtl/*.sv sim/sync_tb.sv sim/ext_tb.sv
vsim -batch -do "do sim/run.do" work.sync_tb
vsim -batch -do "do sim/run.do" work.ext_tb
```

`sync_tb` 比较四次采集的全部 400 列数据。`ext_tb` 检查外部 AM 触发、载波测频以及纯载波和无信号时的回退行为。

本次上板验证的 SOF 用户码为 `0x002DF355`。重新编译的文件校验值可能不同。
