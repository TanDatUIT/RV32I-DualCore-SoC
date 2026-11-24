# Final Project SoC — Dual-Core RV32I + Dual-SRAM + Mini-NPU + DMA + Security (`RTL → GDSII`)

Đồ án cuối khóa **VM1 — Physical Design** trên tiến trình **Cadence GPDK 45 nm** (`Final_Project_SoC_datdat/`, nhánh hiện tại `agent/soc-dualcore`).
- Bản **Single-Core baseline** đã được backup nguyên vẹn tại nhánh `backup/singlecore-v1` (tag `v1.0-singlecore-backup`) và file `../backup_Final_Project_SoC_datdat_singlecore_20261124.tar.gz`.
- Thư mục cũ `../Final_Project_SoC/` được giữ nguyên làm bản tham khảo, không bị chỉnh sửa.

---

## 1. Kiến trúc SoC (`rtl/soc_top.v`)

SoC đáp ứng toàn bộ yêu cầu bắt buộc và tích hợp đủ các nhóm điểm cộng PPA, **Dual-Core AMP**, Dual-SRAM, DMA, NPU, SPI, bảo mật và đo hiệu năng:

| Khối | File RTL | Chức năng & Tối ưu |
|---|---|---|
| **Dual-Core CPU (`u_cpu0`, `u_cpu1`)** | `rtl/rv32i/{rv32i_core,rv32i_alu,rv32i_regfile}.v` | 2 lõi RV32I 5 tầng pipeline độc lập (Hart 0 boot `0x0000_0000`, Hart 1 khởi động qua `CORE1_BOOT_PC`), ALU dùng chung adder 33-bit & barrel shifter (`-27.7%` cell), RegFile async reset Scan-DRC clean + WB-to-ID bypass. |
| **DMA Master** | `rtl/dma/soc_dma.v` | Master thứ 3: DMA word 32-bit (`0x1000_0100`), hỗ trợ `src_inc`/`dst_inc`, nạp thẳng ma trận sang Mini-NPU. |
| **System Bus** | `rtl/bus/soc_bus.v` | Harvard 2 kênh với trọng tài **Round-Robin zero-starvation**: Kênh I-SRAM (`CPU0 / CPU1 / D-Bus`), Kênh Data/MMIO 3-Master (`CPU0 / CPU1 / DMA`), xuất `o_sys_master_id`, khóa ghi vùng Boot. |
| **Dual-SRAM 8 KB** | `rtl/mem/sram_ctrl.v` (`2× sram_2k_macro`) | `I-SRAM` chia sẻ (`0x0000_0000–0x0FFF`) + `D-SRAM` chia sẻ (`0x0000_1000–0x1FFF`), đọc/ghi word 2 chu kỳ, `sb/sh` RMW 4 chu kỳ. |
| **Mini-NPU (4×4 Systolic)** | `rtl/accel/{pe,accelerator_top,accel_wrapper}.v` | 16 PE với Operand Isolation, Diagonal Systolic Skewing chuẩn, Post-Proc (`ReLU` + `>>>` + `INT8 Clamp`), `A_PACK/B_PACK`. |
| **HW CRC-32** | `rtl/periph/soc_crc32.v` | IEEE 802.3 (`0xEDB88320`, `0x2000_0300`), `DATA_BYTE` (1 cyc) & `DATA_WORD` (4 cyc). |
| **SysCtrl, Security & SMP** | `rtl/periph/soc_sysctrl.v` | `BOOT_LOCK` (RW1S), Watchdog Timer (`0x5A5AA5A5`), Perf (`MCYCLE`, `MINSTRET0`, `MINSTRET1`), **`HART_ID`**, **`CORE1_CTRL`/`BOOT_PC`**, **Atomic `SPINLOCK`**, **`MBOX_0TO1`/`1TO0`**, `SOC_ID`. |
| **SPI Master** | `rtl/periph/soc_spi.v` | 8-bit full-duplex, đủ 4 mode `(CPOL, CPHA)`, chia tần & auto/manual `CS_n` (`0x2000_0400`). |
| **Timer / UART / GPIO** | `rtl/periph/soc_{timer,uart,gpio}.v` | Timer 32-bit, UART 8-N-1 (`PR_UART_CLKS_PER_BIT`, counter 16-bit gọn), GPIO 16-bit (`IN/OUT/OE`). |

Chi tiết giao thức thanh ghi và kế hoạch verification bàn giao cho team UVM xem tại [`docs/SOC_SPEC_FOR_UVM.md`](docs/SOC_SPEC_FOR_UVM.md).

---

## 2. Firmware & Testbench

- `firmware/bootloader/bootloader.s`: Secure UART Bootloader tích hợp xác thực **HW CRC-32** (từ chối bằng `NAK 0x15` nếu sai CRC, bật `BOOT_LOCK` + gửi `EOT 0x04` trước khi nhảy `0x0000_0200` nếu đúng).
- `firmware/apps/app_update.s`: Ứng dụng nạp qua UART, ghi `GPIO_OUT = 0xCAFE` (`0x2000_0204`) và gửi `"OK!"` qua UART.
- `firmware/tests/soc_full_test.s`: Chương trình tự kiểm tra toàn SoC (RV32I ISA + hazards + D-SRAM RMW + DMA + Mini-NPU 4×4 + Post-Proc + Timer + SPI 4 modes + HW CRC32 `"123456789"` = `0xCBF43926` + Boot-Lock + Perf Counters + Watchdog reboot).
- `sim/tb_soc_full.v` & `sim/tb_soc_bootloader.v`: Self-checking testbenches cho Cadence Xcelium (`scripts/run_sim.sh`).

---

## 3. Kiểm tra ở Local & Chạy trên Server `vm1`

```bash
# 1. Kiểm tra Verilator lint toàn RTL (không chạy mô phỏng ở local)
./lint.sh

# 2. Biên dịch lại firmware nếu sửa .s
python3 scripts/rv32i_asm.py firmware/bootloader/bootloader.s firmware/bootloader/bootloader.hex 0x00000000
python3 scripts/rv32i_asm.py firmware/apps/app_update.s firmware/apps/app_update.hex 0x00000200
python3 scripts/rv32i_asm.py firmware/tests/soc_full_test.s firmware/tests/soc_full_test.hex 0x00000000

# 3. Khi vào LAN trường (192.168.26.x), đẩy code & chạy trọn flow trên vm1
./scripts/push_to_server.sh
./scripts/run_remote.sh sim          # Xcelium RTL (tb_soc_full + tb_soc_bootloader)
./scripts/run_remote.sh syn          # Genus Baseline 100 MHz
./scripts/run_remote.sh syn_icg      # Genus + ICG Clock Gating (TLATNTSCAX*)
./scripts/run_remote.sh sweep        # Quet tan so Genus (250/200/150/100 MHz)
./scripts/run_remote.sh lec          # Conformal LEC (RTL vs Netlist)
./scripts/run_remote.sh pnr          # Innovus 2-Corner PnR (Dual-SRAM Top-Left/Top-Right)
./scripts/run_remote.sh tempus       # Tempus 2-Corner STA Sign-off
./scripts/run_remote.sh gls          # Xcelium Gate-Level Sim sau PnR
./scripts/pull_results.sh            # Kéo outputs/ và reports/ về local
```

---

## 4. Giới hạn kit GPDK45 trên `vm1` (ghi rõ vào báo cáo)

| Vấn đề | Ảnh hưởng | Cách xử lý |
|---|---|---|
| PDK chỉ có LEF/LIB, **không có GDS** của stdcell/macro | `streamOut` xuất GDS phục vụ kiểm tra flow, không đủ làm sign-off LVS/DRC với foundry | Ghi rõ trong báo cáo |
| `qrc/gpdk045.tch` lỗi decrypt trên Innovus 21.19 (`IMPEXT-1211`) | Không chạy được QRC high-effort | `setExtractRCMode -engine postRoute -effortLevel low` (giống Lab SIGN OFF) |
| Thư viện có cell ICG (`TLATNTSCAX*`, `TLATNCAX*`) | Hỗ trợ ICG clock gating trong Genus (`SOC_ENABLE_ICG=1`) | Bật qua `SOC_ENABLE_ICG=1` để so sánh PPA Baseline vs ICG |
| Không có well-tap / endcap cell | Bỏ qua `addWellTap` / `addEndCap` | Ghi rõ trong báo cáo |
| Không có `.cl` current library | Voltus rail engine không phân tích được sụt áp mV | `catch` trong script, ghi IR-drop = **N/A** |
| License 1 CPU | Thời gian chạy tuần tự | `max_cpus 1`, `setMultiCpuUsage -localCpu 1` |

---

## 5. Trạng thái xác minh Dual-Core & Lưu ý bằng chứng

- **Đã xác minh ở local:**
  - `./lint.sh` (Verilator 5.029): **0 lỗi, 0 cảnh báo** trên toàn bộ 18 module (`default_nettype none`/`wire` đầy đủ).
  - **Yosys GPDK45 (`reports/yosys_gpdk45/opt_loop_summary.rpt`):** `soc_top` Dual-Core = `27,591 cells` (`4,914 FFs`, `22,675 Comb`), `2 SRAM`, tổng diện tích `88,713.99 µm²` (`Seq Area = 30,293.68 µm²`); ALU unified barrel shifter tiết kiệm `-27.7%` (`634 cells`, `1,206.92 µm²`).
  - **Vivado 2022.2 OOC Synth (`reports/vivado/timing_summary.rpt`, gồm virtual I/O delays):** `6,540 LUTs`, `4,928 FFs`, `2 RAMB36E2`, `WNS = +4.277 ns`, `WHS = +0.026 ns` @ 100 MHz (`0/9,701` fail, `0` latches, `0` loops).
  - **Vivado 2022.2 OOC Post-Route P&R (`reports/vivado/impl_*`):** `6,433 LUTs`, `4,928 FFs`, `2 RAMB36E2`, **`WNS = +2.202 ns`**, **`WHS = +0.010 ns`** (`0/9,647` fail), `0 DRC`, **`0 routing errors`** (`10,524` fully routed nets, `1` net with explicit gaps ở chế độ OOC), Power `0.305 W` (`0.016 W` dynamic + `0.288 W` static). **Lưu ý:** chỉ số post-route là **OOC register-to-register** (chưa áp `set_input_delay`/`set_output_delay` do chế độ OOC không có IOBUF).
- **Chờ chạy trên `vm1` (LAN trường) & UVM:**
  - `reports/syn/*` và `reports/pnr/*` hiện vẫn là kết quả **Single-Core baseline** (`u_cpu`, 17/11/2026); `reports/syn/frequency_sweep_summary.md` đang trống — cần chạy lại `sim`, `syn`, `sweep`, `lec`, `pnr`, `tempus` cho netlist Dual-Core (`u_cpu0`/`u_cpu1`).
  - Dual-Core `TEST 5B` (SMP `SPINLOCK`/`MBOX`/`MINSTRET1`/`WDT`) và coverage UVM chưa chạy mô phỏng ở local theo quy tắc workspace.
  - Ghi chú tín hiệu: `o_instr_retired` trong `rv32i_core.v` (`reg_memwb_valid && !i_soft_rst`) giữ mức `1` trọn chu kỳ WB cho mỗi lệnh hoàn tất (liên tiếp khi pipeline không stall), `soc_sysctrl` đếm đúng 1 lệnh mỗi `posedge i_clk`.
