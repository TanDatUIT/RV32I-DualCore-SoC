# Gói Đặc tả & Kiểm chứng Chức năng — Đồ án VM1 Dual-Core RV32I SoC

Thư mục này chuẩn hóa toàn bộ tài liệu **Đặc tả IP/SoC** và **Testplan 14 cột** cho đồ án `Final_Project_SoC_datdat` (`soc_top`) ở quy mô gọn, dễ rà soát và dễ bảo vệ trước hội đồng (mỗi IP tập trung đúng **1 Happy Case + 1–3 Corner Cases cốt lõi**, đối chiếu 100% với RTL, UVM và báo cáo coverage thật).

## 1. Cấu trúc tài liệu

| Tệp / Thư mục | Nội dung |
|---|---|
| [`SOC_SPEC_OVERVIEW.md`](SOC_SPEC_OVERVIEW.md) | Đặc tả SoC cô đọng: sơ đồ khối `soc_top`, Memory Map, kiến trúc Dual-Core + DMA + Mini-NPU + Dual-SRAM, luồng Bootloader, WDT và bảng hỏi-đáp phản biện. |
| [`ip_specs/`](ip_specs/) | 11 thẻ đặc tả ngắn (~1 trang/IP): `01_rv32i_core` → `11_soc_sysctrl`, đủ 5 mục *(Nhiệm vụ, Giao diện, Thanh ghi/Điều khiển, Cơ chế/FSM, Checklist Happy + Corner Cases)*. |
| [`VM1_SOC_Testplan_v1.csv`](VM1_SOC_Testplan_v1.csv) | Bảng Testplan chuẩn 14 cột kèm khối thống kê `HIGH`/`LOW` ở đầu sheet (mở trực tiếp bằng Excel / LibreOffice Calc). |
| [`VM1_SOC_Testplan_v1.md`](VM1_SOC_Testplan_v1.md) | Bản Markdown của Testplan để đọc và review trực tiếp trên GitHub/Obsidian, đồng bộ 100% với tệp `.csv`. |

## 2. Danh sách 11 IP Specs

1. [`01_rv32i_core.md`](ip_specs/01_rv32i_core.md) — `rv32i_core` + `rv32i_alu` + `rv32i_regfile`
2. [`02_soc_bus.md`](ip_specs/02_soc_bus.md) — `soc_bus` (Dual-Channel Harvard + 3-Master Round-Robin + Boot-Lock)
3. [`03_sram_ctrl.md`](ip_specs/03_sram_ctrl.md) — `sram_ctrl` + `sram_2k_macro` (I-SRAM / D-SRAM RMW)
4. [`04_mini_npu.md`](ip_specs/04_mini_npu.md) — `accel_wrapper` + `accelerator_top` + `pe` (Mini-NPU 4×4 + Post-Proc)
5. [`05_soc_dma.md`](ip_specs/05_soc_dma.md) — `soc_dma` (32-bit Word DMA Engine)
6. [`06_soc_uart.md`](ip_specs/06_soc_uart.md) — `soc_uart` (8-N-1 UART TX/RX + 3-FF sync + glitch reject)
7. [`07_soc_timer.md`](ip_specs/07_soc_timer.md) — `soc_timer` (32-bit Down-Counter one-shot / periodic)
8. [`08_soc_gpio.md`](ip_specs/08_soc_gpio.md) — `soc_gpio` (16-bit GPIO + 2-FF input sync)
9. [`09_soc_crc32.md`](ip_specs/09_soc_crc32.md) — `soc_crc32` (HW IEEE 802.3 CRC-32)
10. [`10_soc_spi.md`](ip_specs/10_soc_spi.md) — `soc_spi` (8-bit Full-Duplex SPI Master 4 modes)
11. [`11_soc_sysctrl.md`](ip_specs/11_soc_sysctrl.md) — `soc_sysctrl` (Boot-Lock, WDT, Perf, Dual-Core SMP IPC)

## 3. Tóm tắt bằng chứng thật mới nhất (`17/12/2026`, `vm2` QuestaSim 2021.2_1)

- **UVM Regression:** **6 / 6 PASS**, `UVM_ERROR : 0`, `UVM_FATAL : 0`, `Total Mismatches : 0`
- **Total Coverage (filtered view):** **`92.57%`** ([`uvm/sim/cov/cov_summary.rpt`](../../uvm/sim/cov/cov_summary.rpt))
- **Functional Covergroups (8 CGs):** **`98.29%`** (`309 / 339` bins; `6/8` đạt `100.00%`)
- **SVA Assertions:** **`11 / 11 (100.00%)`** (`0` failures) · **Cover Directives:** **`4 / 4 (100.00%)`** · **FSM States:** **`39 / 39 (100.00%)`**

## 4. Hướng dẫn kiểm tra nhanh cho thành viên nhóm (Vivado & QuestaSim)

- **Kiểm chứng bằng chứng UVM offline (không cần EDA tool):**
  ```bash
  ./uvm/scripts/verify_uvm_evidence.sh
  ```
- **Chạy mô phỏng thuần Verilog trên Vivado (`xsim`) / Xcelium:**
  - RTL: `rtl/filelist_soc.f` + mô hình SRAM `sim/sram_2k_macro.v`
  - Testbench: `sim/tb_soc_full.v` (dùng `firmware/tests/soc_full_test.hex`) và `sim/tb_soc_bootloader.v` (dùng `firmware/bootloader/bootloader.hex` + `firmware/apps/app_update.hex`)
  - Tổng hợp Vivado FPGA: dùng `scripts/vivado_sram_2k_synth.v`, `scripts/run_vivado_synth.tcl`, `scripts/run_vivado_impl.tcl`
- **Chạy lại trọn bộ UVM trên server `vm2` (LAN trường):**
  ```bash
  ./uvm/scripts/push_to_vm2.sh
  ./uvm/scripts/run_vm2.sh regress
  ./uvm/scripts/pull_vm2_logs.sh
  ./uvm/scripts/verify_uvm_evidence.sh
  ```
