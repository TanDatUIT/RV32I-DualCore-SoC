# Báo Cáo Đóng Độ Phủ Kiểm Chứng UVM — Mục 6 (`Final_Project_SoC_datdat`)

- **Ngày thực hiện:** `2026-11-27` (`15:19 +0700`)
- **Nền tảng mô phỏng:** Siemens QuestaSim-64 `2021.2_1` trên server `vm2` (`s23520244@asiclab:~/RV32I/uvm/sim`), chạy nền cô lập qua `tmux` session `pd_step6_uvm` (log `/tmp/pd_step6_uvm.log`; `vm2` không cài sẵn `screen`, dùng `tmux` tương đương).
- **Trạng thái RTL:** Toàn bộ `rtl/` giữ nguyên 100% (không chỉnh sửa bất kỳ file RTL hay script PnR/ECO nào).
- **Kết quả Regression (6 tests, merged vào `cov/merged.ucdb`):** **PASS 6/6**, **`UVM_ERROR : 0`**, **`UVM_FATAL : 0`**, **`SVA Failure : 0`**, **`Total Mismatches : 0`**, **`Compile/vopt Errors : 0, Warnings : 0`**.

---

## 1. Bảng Đối Chiếu Độ Phủ Tổng Thể (Trước vs Sau Mục 6)

| Hạng mục (`vcover report -summary`) | Trước (Baseline `25/11`) | Sau Mục 6 (`27/11`) | Biến thiên ($\Delta$) | Trạng thái |
|---|---:|---:|---:|---|
| **Total Coverage (filtered view)** | **70.01%** | **92.57%** | **+22.56%** | **ĐẠT (> 85%)** |
| **Assertions (SVA)** | 10 / 11 (90.90%) | **11 / 11 (100.00%)** | +9.10% | **100% PASS** |
| **Directives (SVA Cover)** | 3 / 4 (75.00%) | **4 / 4 (100.00%)** | +25.00% | **100% HIT** |
| **Covergroups (8 CGs)** | **70.71%** (167 / 339 bins) | **98.29%** (309 / 339 bins) | **+27.58%** (+142 bins) | **6/8 CG đạt 100%** |
| **FSM States** | 37 / 39 (94.87%) | **39 / 39 (100.00%)** | +5.13% | **100%** |
| **FSM Transitions** | 44 / 62 (70.96%) | **48 / 62 (77.41%)** | +6.45% | Đã đóng RMW I-SRAM + UART glitch |
| **Branches** | 1175 / 2796 (42.02%) | **917 / 971 (94.43%)** | **+52.41%** | RTL DUT scope chuẩn |
| **Conditions** | 212 / 597 (35.51%) | **137 / 161 (85.09%)** | **+49.58%** | RTL DUT scope chuẩn |
| **Expressions** | 258 / 333 (77.47%) | **256 / 290 (88.27%)** | +10.80% | RTL DUT scope chuẩn |
| **Statements** | 2567 / 3811 (67.35%) | **1486 / 1516 (98.02%)** | **+30.67%** | RTL DUT scope chuẩn |
| **Toggles** | 13813 / 18342 (75.30%) | **14231 / 16904 (84.18%)** | +8.88% | RTL DUT scope chuẩn |

> **Ghi chú kỹ thuật quan trọng về phạm vi đo Code Coverage (`vopt`):**  
> Ở bản `Makefile` baseline, `vlog +cover=bcesft` chỉ bật cho RTL DUT, nhưng lệnh `vopt +acc +cover=bcesft` vô tình ghi đè toàn cục khiến QuestaSim đo cả nhánh/điều kiện lỗi (`uvm_error`/`uvm_fatal` và macro nội bộ) trong gói testbench `soc_uvm_pkg` (`1,813` Branches / `433` Conditions / `2,096` Statements, chỉ đạt `18.53%` Branch). Đã sửa `vopt` trong `uvm/sim/Makefile` thành `+cover=bcesft+soc_top.` theo chuẩn công nghiệp UVM: chỉ đo RTL Code Coverage trên toàn bộ phân cấp DUT `u_soc_top` (và SVA + 8 Functional Covergroups), không pha tạp mã testbench. Ngay trên **cùng tập RTL DUT `u_soc_top`**, bài test mới `soc_cov_closure_test` kéo mạnh thực chất:
> - `u_cpu0` Branches `87.03% -> 97.22%`, Statements `96.29% -> 99.25%`
> - `u_cpu1` Branches `71.29% -> 96.29%`, `u_cpu1/u_alu` Branches `50.00% -> 95.45%`, Toggles `60.83% -> 99.34%`
> - `u_isram_ctrl` FSM States `60.00% -> 100.00%`, Branches `76.66% -> 93.33%`, Conditions `33.33% -> 100.00%`
> - `u_sysctrl` Branches `80.59% -> 95.52%`, Statements `88.88% -> 100.00%`, Expressions `66.66% -> 100.00%`
> - `u_spi` Branches `88.37% -> 97.67%`, Expressions `20.00% -> 100.00%`
> - `u_timer` Branches `85.00% -> 95.00%`, Statements `94.73% -> 100.00%`, Toggles `38.02% -> 80.98%`
> - `u_gpio` Branches `92.30% -> 100.00%`, Statements `100.00%`
> - `u_bus` Branches `89.77% -> 93.18%`, Expressions `76.76% -> 90.90%`

---

## 2. Chi Tiết 8 Functional Covergroups (`cov_func_details.rpt`)

| # | Covergroup | Trước | Sau Mục 6 | $\Delta$ | Các lỗ hổng đã đóng |
|---:|---|---:|---:|---:|---|
| 1 | `cg_uart_boot` | 100.00% | **100.00%** | 0.00% | Giữ nguyên 100% từ bộ bootloader & stress tests |
| 2 | `cg_rv32i_hazards` | 79.38% | **89.44%** | **+10.06%** | Đóng đủ `blt/bge/bltu/bgeu` (taken & not-taken), `fwd_exmem`/`fwd_memwb` cho `alu_r`/`auipc` |
| 3 | `cg_sram_rmw` | 60.41% | **96.87%** | **+36.46%** | Đóng đủ `half_lo/hi`, `byte_wr0..3` trên D-SRAM (`0x1400`) & I-SRAM (`0x0E00`), đóng 8/8 `isram_if_dbus` & 4/8 `dsram_par_if` |
| 4 | `cg_npu_post` | 66.66% | **100.00%** | **+33.34%** | Đóng đủ `reg_data` (`A_DATA`/`B_DATA`), `-128/127/0`, `sh_large`, `zero_acc`, `neg_underflow` và **20/20** `cx_post_sign` |
| 5 | `cg_dma_bus` | 45.27% | **100.00%** | **+54.73%** | Đóng đủ **36/36** cross bins (`4 inc_mode × 5 len × {no_contend, cpu_contend}`) |
| 6 | `cg_spi_master` | 49.00% | **100.00%** | **+51.00%** | Đóng đủ **40/40** `cx_spi` (`4 modes × {manual_cs, auto_cs} × 5 patterns`) và **4/4** `clkdiv` (`0, 1, 2, 4`) |
| 7 | `cg_security_wdt` | 83.33% | **100.00%** | **+16.67%** | Đóng `<unlocked, boot_region>` (`0x01F0`), `<locked, app_region>` (`0x0E00`), `kick_bad_key`, `kick_ok` |
| 8 | `cg_dualcore_smp` | 81.66% | **100.00%** | **+18.34%** | Đóng `HART_ID` từ DMA, `c1_disabled`, `c1_rst_pulse`, `mbox01/10_rd_noclr`, `<m_dma,win_dma,locked>`, `all3_req` |
| | **Trung bình 8 CG** | **70.71%** | **98.29%** | **+27.58%** | **6/8 Covergroups đạt tuyệt đối 100.00%** |

### Giải trình trung thực các bin chưa hit (30 / 339 bins)
- **`cg_rv32i_hazards` (26 bins):** Trong RTL `rv32i_core.v` ghép với `sram_ctrl.v` (độ trễ I-Fetch 2 chu kỳ, `w_if_start` đợi `!reg_if_busy`), hai tầng `reg_ifid_valid` và `reg_idex_valid` không bao giờ đồng thời bằng `1` trên cùng một xung nhịp. Do đó `w_load_use` (`load_use_stall`, 7 bins) và `idex_jump && exmem_memop` (`jal_after_mem`, 3 bins) là **structurally unreachable** ở thiết kế RTL đóng băng này (mặc dù firmware vẫn thực thi đầy đủ chuỗi lệnh `lw -> add/addi/sw/beq/jalr` và `sw/lw -> jal/jalr`). Phần còn lại chủ yếu là các tổ hợp cross bị che ưu tiên trong `sample_cpu_pipe` (`br_taken` có ưu tiên cao hơn `fwd_memwb` trên lệnh nhảy).
- **`cg_sram_rmw` (4 bins):** 4 bin cuối cùng thuộc `<dsram, {half/byte}, dsram_par_if>` phụ thuộc căn pha chính xác giữa chu kỳ thứ 4 của RMW trên D-SRAM và trạng thái `LP_IS_IMEM1` trên I-SRAM.

---

## 3. SVA Assertions & Cover Directives (`cov_assert_details.rpt`)

- **Assertions: `11 / 11 (100.00%)`, `0 Failures`**:
  - Đã kích hoạt thành công assertion cuối cùng còn thiếu trước đó: **`ast_boot_lock_no_isram_we`** (`Pass Count = 1`, `Failure = 0`) bằng thao tác ghi hợp lệ vào vùng App I-SRAM `0x0000_0E00` khi `BOOT_LOCK = 1`.
- **Directives (Cover Properties): `4 / 4 (100.00%)`**:
  - Đã kích hoạt thành công directive cuối cùng còn thiếu: **`cov_rr_3way_contend`** (cả 3 master CPU0 + CPU1 + DMA đồng thời tranh chấp Data/MMIO Bus).

---

## 4. Danh Sách Bài Test Regression & Tài Nguyên Đã Tạo/Cập Nhật

| File | Vai trò |
|---|---|
| `firmware/tests/soc_cov_closure.s` | Chương trình hợp ngữ RV32I đóng độ phủ toàn diện (`721 words`, nằm gọn dưới `0x0B44`, vùng scratch I-SRAM `0x0E00` an toàn) |
| `firmware/tests/soc_cov_closure.hex` | File hex biên dịch bằng `python3 scripts/rv32i_asm.py` |
| `uvm/tb/tests/soc_cov_closure_test.sv` | UVM test mới chạy `soc_cov_closure.hex` song song với kích thích GPIO corner/random và UART RX glitch + byte `0xA5`/`0x5A` (`14,765 cycles`, `MCYCLE=13853`, `MINSTRET0=3263`, `MINSTRET1=1145`, `0 errors`) |
| `uvm/tb/soc_uvm_pkg.sv` | Thêm `` `include "soc_cov_closure_test.sv" `` |
| `uvm/sim/Makefile` | Thêm `cov_hex`, `+COV_HEX`, đưa `soc_cov_closure_test (seed=401)` vào `regress` (giữ nguyên 5 test cũ), chuẩn hóa `vopt +acc +cover=bcesft+soc_top.` |

### Bảng kết quả 6 test trong `make regress`
| Test | Seed | Scoreboard Mismatches | `UVM_ERROR` | `UVM_FATAL` | Kết quả |
|---|---:|---:|---:|---:|---|
| `soc_full_selfcheck_test` | 101 | 0 | 0 | 0 | **PASS** |
| `soc_bootloader_test` | 202 | 0 | 0 | 0 | **PASS** |
| `soc_random_stress_test` | 301 | 0 | 0 | 0 | **PASS** |
| `soc_random_stress_test` | 302 | 0 | 0 | 0 | **PASS** |
| `soc_random_stress_test` | 303 | 0 | 0 | 0 | **PASS** |
| `soc_cov_closure_test` | 401 | 0 | 0 | 0 | **PASS** |
