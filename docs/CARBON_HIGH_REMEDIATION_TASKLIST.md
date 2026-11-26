# Task List & Chi Tiết Chỉnh Sửa Sau Hậu Kiểm Gemini 4 Carbon (High) — ĐÃ HOÀN TẤT

> **Báo cáo nguồn:** [`reports/review_agy_carbon_high_20261126.md`](../reports/review_agy_carbon_high_20261126.md) (`2026-11-26 10:05`)  
> **Phán quyết ban đầu:** `CONDITIONAL PASS` (`0 [CRITICAL]`, `4 [MAJOR]`, `4 [MINOR]`)  
> **Trạng thái sau xử lý (`2026-11-26 10:34`):** **Đóng sạch 4/4 `[MAJOR]` và 4/4 `[MINOR]`** với bằng chứng log thực chạy đầy đủ trên đĩa.

---

## 1. Bảng Task List & Kết Quả Thực Đo Sau Chỉnh Sửa

| ID | Mức độ | Hạng mục | File đã sửa / tạo | Kết quả thực đo trên server | Trạng thái |
| :---: | :---: | :--- | :--- | :--- | :---: |
| **T1** | `[MAJOR]` | **Làm sạch Conformal LEC (`0 Non-equivalent`)** | `scripts/run_lec.do` | **PASS 100% cả 3 chặng (`0 Non-equivalent`):**<br>• `RTL → soc_syn.v`: `4,932 / 4,932 Equivalent` (`reports/lec/lec_rtl2syn.log`)<br>• `RTL → Base55 soc_top_pnr_lec.v`: `4,932 / 4,932 Equivalent` (`reports/lec/lec_rtl2pnr.log`)<br>• `RTL → FP6_icg_u65/soc_top_pnr_lec.v` (161 ICG): `4,931 / 4,931 Equivalent` (`reports/lec/lec_rtl2fp6_icg.log`) | ✅ **DONE** |
| **T2** | `[MAJOR]` | **Sửa Tempus sang chuẩn MMMC 2-View thật** | `scripts/run_tempus_soc.tcl` | Xóa sạch lỗi Hold giả `-0.331 ns` & 14 cảnh báo `IMPSYC-2` (`0` physical cell):<br>• `Base55` MMMC (`±5%` OCV): Setup `-1.875 ns`, Hold `-0.031 ns`, Power `3.5604 mW` (`reports/pnr/tempus/`)<br>• `Base55` MMMC (Nominal): Setup `-1.279 ns` (`9` paths), Hold `-0.007 ns` (`8` paths) (`reports/pnr/tempus_nominal/`)<br>• `FP6_icg_u65` MMMC (`±5%` OCV): Setup `-0.606 ns` (`13` paths), Hold `-0.043 ns`, Power `0.8996 mW` (`-74.7%`)<br>• `FP6_icg_u65` MMMC (Nominal): Setup `-0.071 ns` (`4` paths, ~`99.3 MHz`), Hold `-0.016 ns` | ✅ **DONE** |
| **T3** | `[MAJOR]` | **Đóng nốt `3 ps` Setup & `1` DRC trên `FP6 (ICG 65%)`** | `scripts/eco_fp6_golden.tcl` | **TIMING+DRC+MAXCAP MET @ 100 MHz (Innovus 2-Corner OCV+CPPR):**<br>• **Setup:** **`WNS = +0.034 ns`, `TNS = 0.000 ns`, `0` Violating Paths**<br>• **Hold:** **`WNS = +0.142 ns`, `TNS = 0.000 ns`, `0` Violating Paths**<br>• **Vật lý & DRV:** **DRC = `0`, Antenna = `0`, Connectivity = `0`, `max_cap = 0`, `clock_max_tran = 0`** *(công khai minh bạch sau Vòng 2: còn `42` net datapath vượt trần `max_tran` khắt khe `280 ps`, xấu nhất `0.781 ns`, giảm `68%` so với `Base55`; `165` net `max_fanout > 32` là ràng buộc mềm do `.lib` không định nghĩa `max_fanout`)*<br>• **Power:** **`1.6679 mW`** (`-49.0%` so với Base55 `3.2675 mW`), Die **`135,382.4 µm²`** (`-21.8%`) | ✅ **DONE** |
| **T4** | `[MAJOR]` | **Chuẩn hóa nhãn trạng thái bảng Faraday 7 điểm** | `scripts/finish_6pts_faraday.sh`, `reports/pnr/area_ppa_tradeoff_100mhz.md` | Đã phân loại theo timing/DRC thực tế (`GOLDEN SIGN-OFF` cho `FP6 ICG`, `NEAR-MET` cho `FP2/FP3`, `PARTIAL` cho `FP1/Base55`, `FAIL (Density Wall)` cho `FP4/FP5`) và chú thích rõ `Cong. H/V` là Global GCell Overflow trên 11 lớp kim loại. | ✅ **DONE** |
| **T5** | `[MINOR]` | **Hoàn thiện Post-PnR GLS (`tb_soc_bootloader` + `FP6 ICG`)** | `sim/tb_soc_bootloader.v`, `reports/sim/tb_soc_bootloader_pnr.log`, `tb_soc_full_fp6_icg_pnr.log` | Vá cơ chế `fork/join` full-duplex cho `tb_soc_bootloader.v` để tránh race condition giữa Stop bit và TX Start bit ở baudrate `868` (`115200 bps`):<br>• `tb_soc_bootloader` RTL: **PASS 100%** (`483,555 ns`)<br>• `tb_soc_bootloader` Post-PnR GLS (`Base55`): **PASS 100%** (`24,032,675 ns`, `Phase A NAK 0x15`, `Phase B EOT 0x04, GPIO=0xcafe, UART="OK!"`)<br>• `tb_soc_full` Post-PnR GLS (`FP6_icg_u65` 161 ICG): **PASS 100%** khớp từng chu kỳ (`2809/2991`, `MCYCLE=2753`, `CPI x100=292`)<br>• Ghi nhận gốc `GLS_SDF=1`: `slow_vdd1v0_basiccells.v` của GPDK45 thiếu `specify` block cho cell tổ hợp & clock buffer (`109,790` cảnh báo `*W,SDFNSB` trong `tb_soc_full_pnr_sdf.log`), nên mọi GLS chuẩn đều ghi rõ zero-delay `-nospecify -notimingchecks`. | ✅ **DONE** |
| **T6** | `[MINOR]` | **Bổ sung dòng `100.0 MHz (ICG)` vào bảng Genus** | `reports/syn/frequency_sweep_summary.md` | Đã bổ sung đầy đủ kịch bản thứ 5 (`74,051.080 µm²` `-9.53%`, `0.6488 mW` `-70.02%`, `161` ICG cells, `94.26%` FF gated). | ✅ **DONE** |
| **T7** | `[MINOR]` | **Chuẩn hóa thuật ngữ `UVM-1.1d` & cập nhật báo cáo Obsidian** | `01_Chuyên đề VM1 - PD/PD Final Project - SoC RV32I (agent build).md` | Đã sửa nhãn thành **`UVM-1.1d` (`QUESTA_UVM-1.2.3`) trên QuestaSim 2021.2_1**, giải thích rõ lý do hợp thức của `ast_boot_lock_no_isram_we` (`10/11`), và cập nhật đầy đủ toàn bộ bảng Genus / LEC / Innovus / Faraday 7 điểm / Tempus MMMC / GLS / Carbon High. | ✅ **DONE** |
| **T8** | `[INFO]` | **Ghi nhận kiến trúc RTL (đóng băng RTL)** | `rtl/soc_top.v`, `rtl/accel/{pe,accelerator_top}.v` | Ghi rõ trong tài liệu bàn giao: ngoại vi slave cần firmware re-init `CTRL` sau WDT reboot; 2 module kế thừa `pe.v`/`accelerator_top.v` được bọc sạch bởi `accel_wrapper.v`. | ✅ **DONE** |

---

## 2. Chi Tiết Kỹ Thuật Từng Bản Vá Đã Thực Hiện

1. **`scripts/run_lec.do`:**
   - Chuyển `vpx add notranslate module sram_2k_macro -both` lên trước `read library`.
   - Thêm 5 chỉ thị mô hình hóa khớp tối ưu Genus: `set undriven signal 0 -golden`, `set flatten model -seq_constant -seq_constant_x_to 0`, `-seq_merge`, `-gated_clock`, `set analyze option -auto`, và `analyze datapath -module -verbose`.
2. **`scripts/run_tempus_soc.tcl`:**
   - Chuyển sang `read_view_definition $SOC_ROOT/scripts/soc.view` + `outputs/soc_top_pnr_lec.v` (không `FILL*`) + `read_spef -rc_corner rc_worst/rc_best`.
   - Bọc `set_propagated_clock [all_clocks]` trong `set_interactive_constraint_modes [all_constraint_modes -active]` / `{}` (sửa lỗi `TCLCMD-1048`).
3. **`scripts/eco_fp6_golden.tcl`:**
   - Khôi phục `FP6_icg_u65/DBS/routed.enc.dat` → `deleteFiller` → `optDesign -postRoute -drv/-setup/-hold` → `ecoRoute -fix_drc` → `saveNetlist soc_top_pnr_lec.v` → `addFiller` → `ecoRoute -fix_drc` → verify DRC/Ant/Conn (`0/0/0`) → extract RC + Sign-off 2-Corner (`+0.034 ns` Setup, `+0.142 ns` Hold).
4. **`sim/tb_soc_bootloader.v`:**
   - Dùng `fork ... join` kết hợp `send_host_byte` và `recv_soc_byte` ở các byte cuối khung (`0x7F`, byte 3 của mỗi word, byte 3 của CRC32) vì ở baudrate thực `PR_CLKS_PER_BIT = 868`, `soc_uart` phát `rx_valid` tại giữa Stop bit (`4.34 µs` trước khi host chờ hết Stop bit) và CPU phản hồi ngay sau `~0.3 µs`.
