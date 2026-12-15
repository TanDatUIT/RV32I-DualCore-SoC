# Báo Cáo Tổng Hợp Kết Quả Kiểm Chứng và Thiết Kế Vật Lý ASIC: Dual-Core RV32I SoC (GPDK 45nm)

> **Thiết kế:** `soc_top` (Dual-Core RV32I 5-Stage Pipelined SoC, gồm Shared Harvard Dual-SRAM 8 KB, Bus 3-Master Round-Robin, Hardware Spinlock/Mailbox, Secure UART Bootloader tích hợp HW CRC-32 và Boot-Lock, Watchdog Timer, Simple DMA, Systolic 4×4 Mini-NPU kèm Post-Proc, SPI Master 4-Mode, Perf Counters).  
> **Công nghệ và Công cụ:** Cadence GPDK 45nm (`slow_vdd1v0` `0.9V/125°C` Setup, `fast_vdd1v0` `1.1V/0°C` Hold, `2× sram_2k_macro`) · Xcelium 24.03 · QuestaSim 2021.2_1 (`UVM-1.1d`) · Genus 21.10 · Conformal LEC 24.10 · Innovus 21.19 · Tempus 23.14 · Voltus 23.14.  
> **Báo cáo LaTeX chính thức:** `latex_report/BaoCao_DoAn_VM1_SoC_RV32I_NhomPDK.pdf` (**68 trang**, A4, font `Liberation Mono`, 0 lỗi biên dịch, kiểm định độc lập DeepSeek V4.1 Flash **ĐẠT**, đồng bộ nguồn NotebookLM `b18e47ce-8f36-41f8-b01e-320b6721f5d3`).  
> **Ngày cập nhật:** `2026-12-16` (sau khi hoàn tất đóng độ phủ UVM 6/6, Sign-off Voltus Static IR-Drop, chụp 4 ảnh Kitty UVM bổ sung, hậu kiểm độc lập 2 vòng trên NotebookLM và gom gọn thư mục `vm2`).

## 1. Tóm Tắt Các Chỉ Số Chính (Golden Sign-off)

| Hạng mục | Kết quả thực đo |
| :--- | :--- |
| **Lint RTL (Verilator 5.029)** | **PASS 100%**, `0 errors, 0 warnings` trên toàn bộ `16` file RTL (`17` module Verilator lint, `18` unique module Xcelium) và `2` testbench (`16/16` file bọc `` `default_nettype none/wire ``). |
| **Xcelium 24.03 RTL Simulation** | **PASS 2/2**, gồm `tb_soc_full` (`2991` cycles, `MCYCLE=2753`, `MINSTRET0=696`, `MINSTRET1=246`, `TOTAL=942`, `Dual-Core CPI = 2.92`) và `tb_soc_bootloader` (`Phase A NAK 0x15` từ chối CRC sai, `Phase B EOT 0x04`, `GPIO=0xcafe`, `UART="OK!"`, `BOOT_LOCK=1`). |
| **QuestaSim 2021.2_1 `UVM-1.1d` Regression (Closure)** | **PASS 6/6 runs** (`s101`, `s202`, `s301..303`, `s401`, `0 UVM_WARNING/ERROR/FATAL`, `0` scoreboard mismatches, `0` SVA failures). Merged coverage (`vopt +cover=bcesft+soc_top.`, 44 instances): **Total (filtered view) `92.57%`** (`+22.56%` so với baseline `70.01%`), **Assertions `11/11` (`100.00%`)**, **Directives `4/4` (`100.00%`)**, **Covergroups trung bình 8 nhóm `98.29%`** (`6/8` CG = `100.00%`, **Covergroup Bins gộp `309/339 = 91.15%`**), **FSM States `39/39` (`100.00%`)**, **FSM Transitions `48/62` (`77.41%`)**, **Statements `98.02%`**, **Branches `94.43%`**, **Expressions `88.27%`**, **Conditions `85.09%`**, **Toggles `84.18%`**. |
| **Conformal LEC 24.10 (Formal Equivalence)** | **PASS 3/3 (`100.00% Equivalent`, `0 Non-equivalent`):**<br>• `RTL → soc_syn.v`: `4,932 / 4,932` Equivalent<br>• `RTL → Base55 Post-PnR`: `4,932 / 4,932` Equivalent<br>• `RTL → FP6 ICG 65% Post-PnR` (`161` ICG DLATs, `80` Unreachable DFFs): `4,931 / 4,931` Equivalent |
| **Post-PnR Gate-Level Simulation (Xcelium)** | **PASS 3/3 (zero-delay `-nospecify -notimingchecks`):**<br>• `tb_soc_full` (`Base55`): khớp từng chu kỳ RTL (`2809 / 2890 / 2991`, `CPI = 2.92`)<br>• `tb_soc_bootloader` (`Base55`, baudrate thực `868`): PASS 100% (`24,032,675 ns`, `NAK 0x15` → `EOT 0x04, GPIO=0xcafe, UART="OK!"`)<br>• `tb_soc_full` (`FP6_icg_u65`, `161` ICG, `27,283` GLS modules): khớp từng chu kỳ RTL (`2809 / 2991`, `CPI = 2.92`). Bootloader trên FP6 được phủ tương đương hình thức bởi LEC (`4,931/4,931`). |
| **ASIC Sign-off tối ưu (`FP6 ICG 65%`, Post-ECO)** | **Innovus 2-Corner OCV+CPPR @ 100 MHz PASS và Tempus độc lập ~99.3 MHz (vượt ~2× yêu cầu 50 MHz):**<br>• **Innovus Setup (`Slow 0.9V/125°C`):** **`WNS = +0.034 ns`**, `TNS = 0.000 ns`, **`0` Violating Paths**<br>• **Innovus Hold (`Fast 1.1V/0°C`):** **`WNS = +0.142 ns`**, `TNS = 0.000 ns`, **`0` Violating Paths**<br>• **Tempus 23.14 2-View MMMC:** Nominal Setup `-0.071 ns` (`4` paths, ~`99.3 MHz`), Hold `-0.016 ns` (`38` paths). Với OCV `±5%`, Setup là `-0.606 ns` và Hold là `-0.043 ns` do chênh giữa SDC pre-CTS đối xứng với CCOpt `update_io_latency`.<br>• **Vật lý và DRV:** **DRC = `0`**, **Antenna = `0`**, **Connectivity (Innovus) = `0`**, **`max_cap = 0`**, `clock_max_tran = 0` *(ghi nhận rõ: còn `42` net datapath vượt trần `max_tran 280 ps` ở Slow `0.9V/125°C`, xấu nhất `0.781 ns` bằng `2.79×`, đã giảm `68%` so với `Base55` `132` net / `1.853 ns`)*<br>• **Diện tích, Mật độ và Công suất:** Die **`369.00 × 366.89 µm = 135,382.4 µm²`** (**`-21.8%`** vs Base55), Core **`339.00 × 336.87 µm = 114,198.9 µm²`** (`295` rows), **`Core Density #2 = 73.40%`** / **`Placement Row Density = 74.08%`**, `22,067` active instances (`42,497` tổng gồm `20,430` fillers), `4,894` CCOpt sinks (`4,892` DFF + `2` SRAM CLK), Wirelength **`461,309 µm`** (**`-16.4%`**), **Total Power = `1.6679 mW`** (**`-49.0%`** vs Base55 `3.2675 mW`) |
| **Voltus 23.14 Static IR-Drop và RLRP (`FP6 ICG 65%`)** | **PASS với `0` IR / RLRP Violations** (`techonly.cl` `575/575` cells, `VDD=0.900 V`, 4 ideal pads, vectorless `α=0.20`): **VDD IR-Drop max = `0.185 mV`** (instance pin, tương ứng `0.176 mV` tại lớp `metal1_conn`), **VSS Bounce max = `0.199 mV`**, **EIV Drop max = `0.384 mV`** (`0.043% VDD`, nhỏ hơn `117×` ngưỡng `5% = 45 mV`, giảm `51.6%` vs `Base55` `0.794 mV`), `R_eff VDD = 1.362 / 6.168 / 11.105 Ω`, `I_VDD = 1.853 mA` (`-49.0%`), `0` unconnected cells. |

## 2. Kết Quả Tổng Hợp Logic trên Cadence Genus 21.10 (`slow 0.9V / 125°C`)

| Kịch bản | Tần số (MHz) | Chu kỳ (ns) | WNS / TNS (ns) | Diện tích Cell (µm²) | Công suất Genus (mW) | Ghi chú |
| :--- | :---: | :---: | :---: | :---: | :---: | :--- |
| 250.0 MHz (Base) | `250.0` | `4.000` | `+0.0001 / 0.000` | `84,598.206` | `5.5978` | Fmax tổng hợp |
| 200.0 MHz (Base) | `200.0` | `5.000` | `+0.0009 / 0.000` | `83,267.296` | `4.3985` | Không có |
| 150.0 MHz (Base) | `150.0` | `6.667` | `+0.0182 / 0.000` | `82,377.754` | `3.2434` | Không có |
| 100.0 MHz (Base) | `100.0` | `10.000` | `+1.3154 / 0.000` | `81,852.442` | `2.1639` | `19,257` leaf / `4,895` seq |
| **100.0 MHz (ICG)** | **`100.0`** | **`10.000`** | **`+0.3001 / 0.000`** | **`74,051.080`** (`-9.53%`) | **`0.6488`** (`-70.02%`) | `161` ICG (`TLATNTSCAX*`), `4,611/4,892` FFs gated (`94.26%`), `78.88%` toggle saving, `cg_enable_group_clk = +5.4241 ns` |

> *Ghi chú đối soát diện tích và thư viện:* Trong tổng `74,051.080 µm²` sau tổng hợp ICG có `58,051.080 µm²` StdCell và `16,000.000 µm²` của 2× `sram_2k_macro`. Qua các bước CTS, optDesign và Post-ECO trong Innovus, diện tích StdCell tăng `+16.82%` lên `67,817.92 µm²` do chèn `196` clock buffer cùng các buffer sửa hold và sizing. Trong kit GPDK45, `sram_2k_macro.lib` chỉ có góc Nominal (`1.0 V / 25°C`, đơn vị `leakage_power_unit = 1nW` so với `1pW` của stdcell).

## 3. Khảo Sát Đánh Đổi PPA: 7 Điểm Area và Power @ 100 MHz (Innovus 21.19)

> Khảo sát giảm dần Die Area ở tần số cố định `100 MHz` (`Target Util` từ `50%` đến `85%`), kèm cấu hình tối ưu **ICG Clock Gating (`65%`, Post-ECO)**.  
> *Ghi chú định tuyến:* `Cong. H/V (%)` bằng `0.00%` là Global GCell Overflow trên tiến trình 11 lớp kim loại GPDK45. Tuy nhiên khi mật độ vượt ngưỡng `>90%`, tổng chiều dài dây lớp cao `M6..M11` tăng gấp **8 lần** (từ `27.6 mm` ở `FP1` lên `221.7 mm` ở `FP5`).  
> *Đối soát 2 định nghĩa mật độ trên `FP6`:* **`Core Density #2 = 73.40%`** (`(67,817.92 + 16,000) / 114,198.93 µm²`, tính gồm 2 macro trên toàn Core theo `design_summary.rpt`) và **`Placement Row Density = 74.08%`** (`67,817.92 / 91,544.85 µm²`, tỷ lệ StdCell trên diện tích hàng đặt được sau khi trừ 2 macro `16,000 µm²` và halo `6,654.08 µm²`).

| Kịch bản | Target Util | Die Area (µm²) | Core Area (µm²) | Core Density #2 (%) | StdCell Area (µm²) | Wirelength (µm) | Setup WNS / TNS (ns) | Hold WNS / THS (ns) | Skew (ns) | Total Power (mW) | DRC / Ant / Conn | Trạng thái thực tế (Innovus) |
| :--- | :---: | :---: | :---: | :---: | :---: | :---: | :---: | :---: | :---: | :---: | :---: | :--- |
| FP1 (Base 50%) | `0.50` | `189,214.3` | `164,006.8` | `56.19%` | `76,158.3` | `535,005` | `-0.982 / -1.897` | `+0.174 / 0.000` | `0.109` | `3.2260` | `2 / 0 / 0` | PARTIAL (~`91.1 MHz`, 2 Via6 DRC) |
| Base55 (Ref 55%) | `0.55` | `173,208.0` | `149,129.1` | `62.25%` | `76,832.7` | `552,093` | `-0.441 / -1.210` | `+0.186 / 0.000` | `0.120` | `3.2675` | `0 / 0 / 0` | PARTIAL (~`95.8 MHz`, 0 DRC) |
| FP2 (Base 60%) | `0.60` | `159,752.0` | `136,663.2` | `67.77%` | `76,622.4` | `549,480` | `-0.016 / -0.016` | `+0.155 / 0.000` | `0.103` | `3.2339` | `0 / 0 / 0` | NEAR-MET (~`99.8 MHz`, 0 DRC) |
| FP3 (Base 70%) | `0.70` | `138,614.7` | `117,169.2` | `78.77%` | `76,290.6` | `537,808` | `-0.044 / -0.081` | `+0.145 / 0.000` | `0.108` | `3.2168` | `0 / 0 / 0` | NEAR-MET (~`99.6 MHz`, 0 DRC) |
| FP4 (Base 78%) | `0.78` | `125,530.8` | `105,166.0` | **`90.88%`** | `79,573.5` | **`737,155`** | **`-9.708 / -542.05`** | **`-0.610 / -134.63`** | **`0.800`** | **`3.5769`** | `1 / 0 / 0` | **FAIL (Density Wall >90%)** |
| FP5 (Base 85%) | `0.85` | `116,051.4` | `96,505.2` | **`91.56%`** | `72,362.4` | `710,623` | **`-24.708 / -8278.2`** | **`-0.091 / -0.869`** | **`1.188`** | **`3.5406`** | `0 / 0 / 0` | **FAIL (Timing Collapse)** |
| **FP6 (ICG 65%, Post-ECO)** | **`0.65`** | **`135,382.4`** | **`114,198.9`** | **`73.40%`** *(Row `74.08%`)* | **`67,817.9`** | **`461,309`** | **`+0.034 / 0.000`** | **`+0.142 / 0.000`** | **`0.119`** | **`1.6679`** | **`0 / 0 / 0`** | **INNOVUS PASS (100 MHz, 0 MaxCap, 42 max_tran, Tempus ~99.3 MHz)** |

### Nhận xét vật lý 3 vùng đánh đổi PPA
1. **Vùng Sweet Spot không ICG (`FP2 60%` đến `FP3 70%`):** Thu gọn Die từ `189,214 µm²` (`FP1`) xuống `138,615 µm²` (`FP3`, `-26.7%`) rút ngắn đường tín hiệu liên kết giữa `CPU0/CPU1`, `soc_bus` và 2 macro SRAM. Nhờ đó Setup WNS cải thiện từ `-0.982 ns` về `-0.016 ns` (`FP2`) và `-0.044 ns` (`FP3`), đạt `0` DRC và Power đáy `3.2168 mW`.
2. **Bức tường mật độ (Density Wall tại `FP4 78%` và `FP5 85%`):** Khi mật độ thực tế vượt `90%` (`90.88%` đến `91.56%`), bộ định tuyến buộc phải đi vòng lên các lớp kim loại cao khiến dây nối tăng vọt `+37%` (`737 mm`). Clock Skew tăng gấp `7–11×` (`0.800` đến `1.188 ns`), Switching Power tăng ngược `+30%` và Timing suy giảm mạnh (`-9.71 ns` và `-24.71 ns`).
3. **Điểm tối ưu toàn cục (`FP6 ICG 65%`, Post-ECO):** Nhờ ICG Clock Gating giảm `9.53%` diện tích cell và khóa `94.26%` flip-flop, kết hợp 1 vòng ECO hậu định tuyến (`scripts/eco_fp6_golden.tcl`), thiết kế đóng sạch trong Innovus cả **Setup (`+0.034 ns`), Hold (`+0.142 ns`), DRC/Antenna/Connectivity (`0/0/0`) và `max_cap = 0` @ `100 MHz`** (gấp đôi yêu cầu `50 MHz`). Die nhỏ hơn `21.8%` và tổng công suất giảm **`49.0%`** so với `Base55`, chỉ còn `42` net datapath vượt ngưỡng `max_tran 280 ps` (xấu nhất `0.781 ns`, đã giảm `68%` so với `Base55`).

## 4. Sign-off Độc Lập trên Cadence Tempus 23.14 và Cadence Voltus 23.14

### 4.1. Tempus 23.14 (2-View MMMC và SI Crosstalk)

Script `scripts/run_tempus_soc.tcl` chạy theo chuẩn **2-View MMMC (`scripts/soc.view`: `view_setup` = Slow `0.9V/125°C`, `view_hold` = Fast `1.1V/0°C`)** trên netlist sạch không filler (`soc_top_pnr_lec.v`) kèm SPEF có đầy đủ tụ xuyên nhiễu SI (`123K–144K` coupling caps):

| Thiết kế | Chế độ Tempus 2-View MMMC | Setup WNS / TNS (`view_setup`) | Hold WNS / THS (`view_hold`) | Total Power (`view_setup`) |
| :--- | :--- | :---: | :---: | :---: |
| **Base55 (Ref 55%)** | Nominal (`1.00 / 1.00`, SI-Aware) | `-1.279 / -2.877 ns` (`9` paths) | `-0.007 / -0.026 ns` (`8` paths) | `3.5604 mW` |
| **Base55 (Ref 55%)** | Intra-Corner OCV (`±5%`, SI-Aware) | `-1.875 / -11.237 ns` (`24` paths) | `-0.031 / -1.244 ns` (`120` paths) | `3.5604 mW` |
| **FP6 (ICG 65%, Post-ECO)** | Nominal (`1.00 / 1.00`, SI-Aware) | **`-0.071 / -0.156 ns`** (`4` paths, ~`99.3 MHz`) | **`-0.016 / -0.125 ns`** (`38` paths) | **`0.8996 mW`** (`-74.7%`) |
| **FP6 (ICG 65%, Post-ECO)** | Intra-Corner OCV (`±5%`, SI-Aware) | `-0.606 / -4.160 ns` (`13` paths) | `-0.043 / -3.124 ns` (`315` paths) | **`0.8996 mW`** (`-74.7%`) |

> **Giải trình kỹ thuật về chênh lệch giữa Innovus và Tempus:**
> 1. **Chênh lệch Timing trên `FP6` (`+0.034 → -0.071 ns` Setup, `+0.142 → -0.016 ns` Hold):** Trễ datapath trên Path 1 giữa 2 công cụ gần như trùng khít (Tempus `9.785 ns`, nhanh hơn Innovus `9.801 ns` đúng `16 ps`). Nguyên nhân nằm ở **CCOpt `update_io_latency`** trong Innovus đã bù `Source Insertion Delay` bất đối xứng theo mục tiêu `ID Target = 0.800 ns` (`0.371 ns` Launch so với `0.500 ns` Capture ở `view_setup` cho `+129 ps`, và `0.676 ns` Launch so với `0.500 ns` Capture ở `view_hold` cho `+176 ps`). Trong khi đó, Tempus nạp trực tiếp `soc_syn_icg.sdc` pre-CTS đối xứng `0.500 ns` ở cả hai nhánh, cho mức `Fmax ≈ 99.3 MHz` độc lập và vẫn vượt xa ngưỡng `50 MHz`.
> 2. **Chênh lệch Power trên `FP6` (`1.6679 mW` Innovus vs `0.8996 mW` Tempus):** Innovus đặt cứng `Sequential Element Activity = 0.20` trên mọi ngõ ra `Q` của flip-flop (`Combinational = 0.7590 mW`), còn engine Voltus trong Tempus lan truyền hoạt độ thực (`Sequential Element Activity: N.A.`) xuyên qua `161` cell ICG nên `Combinational` giảm `3.63×` còn `0.2090 mW`. Vì vậy mức **`1.6679 mW`** trong bảng PPA là giá trị **bảo thủ an toàn (worst-case vectorless)**.

### 4.2. Voltus 23.14 Static IR-Drop và RLRP (`reports/pnr/voltus/VOLTUS_SUMMARY.md`)

Voltus Standalone (`v23.14-s089_1`, `-accuracy hd`, `scripts/run_voltus_standalone.tcl`) chạy với thư viện PGV `techonly.cl` sinh trực tiếp từ `qrcTechFile`, phủ `575/575` cell (`gsclib045` và `sram_2k_macro`). Thiết lập nguồn gồm `VDD = 0.900 V`, `VSS = 0.000 V`, ngưỡng `5%` (`45.0 mV`), 4 nguồn góc (`SW/SE/NW/NE`) đặt tại giao điểm Core Ring `M11/M10`, hoạt độ vectorless `α = 0.20`:

| Chỉ số Sign-off Voltus 23.14 | `Base55` (`Util 55%`, không ICG) | `FP6_icg_u65` (`ICG 65%`, Post-ECO) | Cải thiện (`FP6` vs `Base55`) | Đánh giá Sign-off |
| :--- | :---: | :---: | :---: | :--- |
| **Tổng công suất (`power.rpt`)** | `3.267 mW` | **`1.668 mW`** | **`-48.9%`** | Khớp khít Innovus |
| **Tổng dòng tải tĩnh (`I_VDD`)** | `3.631 mA` | **`1.853 mA`** | **`-49.0%`** | Giảm gần một nửa dòng |
| **Instances / Current Taps** | `24,096` / `24,106` | `22,067` / `22,077` | `-8.4%` | **0 unconnected cells** |
| **Phần tử điện trở PDN (`VDD`)** | `100,208` | `86,129` | `-14.1%` | Lưới gọn theo Die `-21.8%` |
| **Sụt áp nhánh `VDD` (Avg / Max)** | `0.319 mV` / `0.389 mV` | **`0.136 mV` / `0.185 mV`** *(M1 rail: `0.176 mV`)* | **`-57.4%` / `-52.5%`** | PASS (`<< 45 mV`) |
| **Dội đất nhánh `VSS` (Avg / Max)** | `0.339 mV` / `0.406 mV` | **`0.152 mV` / `0.199 mV`** | **`-55.0%` / `-50.9%`** | PASS (`<< 45 mV`) |
| **Sụt áp hiệu dụng `EIV Drop` (Min / Avg / Max)** | `0.103 / 0.658 / 0.794 mV` | **`0.062 / 0.288 / 0.384 mV`** | **`-56.2%` Avg / `-51.6%` Max** | **PASS (`0.043% VDD`, < `117×` ngưỡng `5%`)** |
| **Điện trở hiệu dụng `R_eff VDD` (Min / Avg / Max)** | `1.897 / 6.682 / 11.677 Ω` | **`1.362 / 6.168 / 11.105 Ω`** | **`-7.7%` Avg `R_eff`** | **0 IR / RLRP Violations** |

## 5. Đóng Độ Phủ Kiểm Chứng UVM trên QuestaSim 2021.2_1 (`uvm/sim/cov/UVM_COV_CLOSURE_SUMMARY.md`)

### 5.1. Tiến Độ Đóng Độ Phủ Tổng Thể (`vcover report -summary cov/merged.ucdb`, 44 instances)

| Hạng mục | Baseline (`25/11`, 5 tests) | Sau Closure (`27/11`, 6 tests) | Biến thiên ($\Delta$) | Ghi chú kỹ thuật |
| :--- | :---: | :---: | :---: | :--- |
| **Total Coverage (filtered view)** | `70.01%` | **`92.57%`** | **`+22.56%`** | Đạt (`> 85%`), phạm vi `vopt +cover=bcesft+soc_top.` |
| **Assertions (SVA)** | `10 / 11` (`90.90%`) | **`11 / 11` (`100.00%`)** | `+9.10%` | `0 Failures` (đóng `ast_boot_lock_no_isram_we`) |
| **Directives (SVA Cover)** | `3 / 4` (`75.00%`) | **`4 / 4` (`100.00%`)** | `+25.00%` | Đóng `cov_rr_3way_contend` (cùng `cov_boot_lock_viol` L99, `cov_wdt_rst_pulse` L122, `cov_rr_2way_cpu_contend` L242) |
| **Covergroups (trung bình 8 CG)** | `70.71%` | **`98.29%`** | **`+27.58%`** | `6/8` CG = `100.00%` (`cg_uart_boot`, `cg_npu_post`, `cg_dma_bus`, `cg_spi_master`, `cg_security_wdt`, `cg_dualcore_smp`) |
| **Covergroup Bins gộp (339 bins)** | `167 / 339` (`49.26%`) | **`309 / 339` (`91.15%`)** | **`+142 bins`** | `26` bins `cg_rv32i_hazards` unreachable (I-Fetch 2 chu kỳ) + `4` bins `cg_sram_rmw` |
| **FSM States / Transitions** | `94.87%` / `70.96%` | **`100.00%` (`39/39`)** / **`77.41%` (`48/62`)** | `+5.13%` / `+6.45%` | Toàn bộ `14` cung FSM còn lại là async hard-reset (`!i_resetn`) giữa giao dịch |
| **Statements / Branches** | `67.35%` / `42.02%` | **`98.02%`** / **`94.43%`** | `+30.67%` / `+52.41%` | Loại nhiễu mã testbench khỏi RTL Code Coverage |
| **Expressions / Conditions / Toggles** | `77.47%` / `35.51%` / `75.30%` | **`88.27%`** / **`85.09%`** / **`84.18%`** | `+10.80%` / `+49.58%` / `+8.88%` | Toggles chưa chạm liên kết `80` Unreachable DFF trong LEC |

### 5.2. Danh Sách 6 Ảnh Chụp Kitty Terminal Thực Tế (Nhúng Độc Lập Trong Chương 3 LaTeX)
- Kiến trúc và biên dịch (`1925×1118`): `latex_report/assets/uvm_arch_compile_kitty.png` ghi lại cây thư mục UVM (`36` file SV trên `12` thư mục) cùng log `vlog`/`vopt` (`0 err / 0 warn`, 9 FSM trên 7 module).
- Log thực thi các bài kiểm thử (`1925×1148`): `latex_report/assets/uvm_tests_logs_kitty.png` trình bày log `soc_bootloader_test` (`s202`), `soc_random_stress_test` (`s301..303`) và `soc_cov_closure_test` (`s401`, `14,765` cycles, `MCYCLE=13853`).
- Quy trình regress và kiểm chứng SPI (`1925×1028`): `latex_report/assets/uvm_boot_stress_detail_kitty.png` chụp `Makefile` regress 6 seeds, log `[SPI_MON]` 4 mode `(CPOL, CPHA)` (`40/40` frames) và UVM Report Summary (`0` warning/error/fatal trên 6/6 runs).
- Độ phủ chi tiết từng module (`1925×1071`): `latex_report/assets/uvm_module_cov_directives_kitty.png` hiển thị bảng RTL Code Coverage **16 instance** từ `cov_code_details.rpt` cùng `4/4` SVA Cover Directives (`cov_summary.rpt` và `soc_sva.sv`).
- Tổng hợp độ phủ và Scoreboard/SVA: `latex_report/assets/questasim_uvm_cov_kitty.png` (`1850×1044`) và `questasim_uvm_sb_sva_kitty.png` (`1900×1043`) chụp bảng `vcover` tổng hợp cùng kết quả Scoreboard và `11/11` SVA assertions.

## 6. Giới Hạn Công Khai Của Kit GPDK 45nm và Trạng Thái Nghiệm Thu

### Voltus IR-Drop và LVS trên GPDK 45nm
Phân tích **Static IR-Drop và RLRP** đã hoàn tất bằng thư viện `techonly.cl` sinh từ `qrcTechFile` (vectorless `α=0.20`, 4 ideal pads, 0 vi phạm). Do bộ kit học thuật thiếu `.cl` dòng chi tiết cho từng stdcell và thiếu `.cdl`/`.gds` gốc của stdcell/macro, quy trình chưa thực hiện được **Dynamic IR-Drop ($L\,di/dt$)**, **EM mức transistor** và **Calibre/Pegasus LVS**. Kiểm tra vật lý hiện dừng ở `Connectivity = 0` trong Innovus và xuất GDS minh họa flow.

### Ràng buộc vật lý và Sign-off mở rộng
Còn `42` net datapath vượt `max_tran 280 ps` (xấu nhất `0.781 ns`, gấp `2.79×` ngưỡng), tiềm ẩn rủi ro tăng short-circuit power, ngoại suy NLDM và nhạy nhiễu xuyên âm. Cây clock CTS dùng `196 Buf / 0 Inv` mặc định và chưa áp NDR `2W2S`, đồng thời thiết kế không chèn Well-Tap, Endcap hay Decap vì thư viện không cung cấp các cell này. Phần STA sử dụng 2-Corner MMMC, chưa có cross-corner/AOCV hay vòng ECO đóng ngược từ Tempus về Innovus. Tín hiệu reset bất đồng bộ `i_resetn` đang đặt `set_false_path`, chưa có Reset Synchronizer hay kiểm tra Recovery/Removal.

### Giới hạn SDF Back-Annotated GLS trên GPDK 45nm
Thư viện Verilog `slow_vdd1v0_basiccells.v` **không định nghĩa khối `specify`** cho các cell tổ hợp và buffer cây clock (`109,790` cảnh báo `*W,SDFNSB` trong `tb_soc_full_pnr_sdf.log`), trong khi `DFF*` vẫn có `$setup/$hold`. Sự thiếu đồng bộ này khiến `GLS_SDF=1` lệch pha và timeout. Vì vậy quy trình xác minh chuẩn kết hợp **Zero-Delay Post-PnR GLS (`3/3` PASS), Formal Conformal LEC (`3/3` `0 Non-equivalent`) và 2-Corner STA (Innovus, Tempus)**.

### Kiến trúc RTL và Watchdog
Dual-Core SMP chia sẻ `I-SRAM` 1RW, tạo ra tranh chấp fetch cộng với trễ `sram_ctrl` 2 chu kỳ nên thực đo `CPI = 2.92`. Hệ thống giao tiếp liên lõi bằng Shared Scratchpad và MMIO Spinlock/Mailbox, không triển khai Cache Coherency, RV32A hay PLIC/CLINT. Các ngoại vi slave (`NPU/SPI/UART/CRC32/Timer`) không nối `w_wdt_rst`, nên firmware cần khởi tạo lại thanh ghi `CTRL` sau Watchdog reboot.

### Trạng thái Nghiệm thu Báo cáo (2026-12-16)
Bản báo cáo `latex_report/BaoCao_DoAn_VM1_SoC_RV32I_NhomPDK.pdf` (**68 trang**, A4, `4,083,295 bytes`) đã vượt qua kiểm tra độc lập (`0` lỗi LaTeX, `0` Overfull `>12pt`, `0` từ cấm, khớp 100% log gốc) và đạt kết luận **ĐẠT** từ kiểm định độc lập DeepSeek V4.1 Flash sau 7 điểm chỉnh cuối (font `Liberation Mono`, thuật ngữ `giả ổn định`, `≈ 115200 bps`, ghi chú `CoreSite 197 × 1.71 µm`, `RLRP VDD/VSS 11.11 / 11.32 Ω`, đổi `bản đồ phân bố sụt áp`). Sau 2 vòng hậu kiểm trên NotebookLM (nguồn `b18e47ce-8f36-41f8-b01e-320b6721f5d3`), cả `9/9` nhóm điểm trừ đều đã đóng, đạt mức đánh giá `9.5–9.75/10` và sẵn sàng bảo vệ.
