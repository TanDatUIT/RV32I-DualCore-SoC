# Final Project SoC — RV32I Dual-SRAM + Mini-NPU + DMA + Security (`RTL → GDSII`)

Đồ án cuối khóa **VM1 — Physical Design** trên tiến trình **Cadence GPDK 45 nm** (`Final_Project_SoC_datdat/`, nhánh `agent/soc-pd-flow`).
Thư mục cũ `../Final_Project_SoC/` được giữ nguyên làm bản tham khảo, không bị chỉnh sửa.

---

## 1. Kiến trúc SoC (`rtl/soc_top.v`)

SoC đáp ứng toàn bộ yêu cầu bắt buộc và tích hợp các gói mở rộng PPA, NPU, Bus/DMA, bảo mật và đo hiệu năng:

| Khối | File RTL | Chức năng & Tối ưu |
|---|---|---|
| **Master CPU (RV32I)** | `rtl/rv32i/{rv32i_core,rv32i_alu,rv32i_regfile}.v` | Pipeline 5 tầng IF/ID/EX/MEM/WB, tách stall front/back, ALU dùng chung adder 33-bit & barrel shifter (`-27.7%` cell), RegFile có async reset + WB-to-ID bypass, hỗ trợ `i_soft_rst` & `o_instr_retired`. |
| **DMA Master** | `rtl/dma/soc_dma.v` | DMA word 32-bit (`0x1000_0100`), hỗ trợ `src_inc`/`dst_inc`, nạp thẳng ma trận sang Mini-NPU. |
| **System Bus** | `rtl/bus/soc_bus.v` | Harvard 2 kênh (I-SRAM fetch chạy song song D-SRAM/MMIO), trọng tài CPU > DMA, khóa ghi vùng Boot. |
| **Dual-SRAM 8 KB** | `rtl/mem/sram_ctrl.v` (`2× sram_2k_macro`) | `I-SRAM` (`0x0000_0000–0x0FFF`) + `D-SRAM` (`0x0000_1000–0x1FFF`), đọc/ghi word 2 chu kỳ, `sb/sh` RMW 4 chu kỳ. |
| **Mini-NPU (4×4 Systolic)** | `rtl/accel/{pe,accelerator_top,accel_wrapper}.v` | 16 PE với Operand Isolation, Diagonal Systolic Skewing chuẩn, Post-Proc (`ReLU` + `>>>` + `INT8 Clamp`), `A_PACK/B_PACK`. |
| **HW CRC-32** | `rtl/periph/soc_crc32.v` | IEEE 802.3 (`0xEDB88320`, `0x2000_0300`), `DATA_BYTE` (1 cyc) & `DATA_WORD` (4 cyc). |
| **SysCtrl & Security** | `rtl/periph/soc_sysctrl.v` | `BOOT_LOCK` (RW1S), Watchdog Timer (`0x5A5AA5A5` kick, phát `o_wdt_rst`), `MCYCLE`/`MINSTRET`, `SOC_ID`. |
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
