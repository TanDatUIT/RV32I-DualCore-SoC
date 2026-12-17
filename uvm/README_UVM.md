# Môi trường UVM Verification cho Dual-Core RV32I SoC (`soc_top`)

Bộ testbench **UVM 1.2 / QuestaSim** đầy đủ cho **Dual-Core RV32I SoC** (`rtl/soc_top.v`), triển khai độc lập trong `uvm/` (không sửa bất kỳ file DUT/RTL/firmware/sim gốc nào) và đóng gói sẵn script đẩy lên server **`vm2`** tại thư mục **`~/RV32I`**.

## 1. Cấu trúc thư mục `uvm/`

| Đường dẫn | Vai trò |
|---|---|
| `uvm/env.sh` | Thiết lập động `RV32I_ROOT` và `UVM_TB_DIR` |
| `uvm/if/soc_pin_if.sv` | Interface chân top-level (clk, resetn, UART 8-N-1, GPIO 16-bit, SPI loopback/responder, `o_wdt_rst`, handshake nạp backdoor I-SRAM) |
| `uvm/if/soc_tap_if.sv` | Passive white-box tap nối vào nội bộ `u_soc_top` (`u_cpu0`, `u_cpu1`, `u_bus`, `u_accel`, `u_dma`, `u_spi`, `u_crc`, `u_sysctrl`) |
| `uvm/sva/soc_sva.sv` | 5 SVA properties gắn qua `bind` từ `SOC_SPEC_FOR_UVM.md` §5.3 (`ast_boot_lock_immutability`, `ast_wdt_one_cycle_pulse_and_park_core1`, `ast_dmem_dma_handshake_stability`, `ast_core1_reset_isolation`, `ast_rr_zero_starvation`) |
| `uvm/tb/soc_uvm_pkg.sv` | Master UVM package nạp TLM, Config, 4 Agents, Scoreboard, 8 Covergroups, Sequences và 4 Tests |
| `uvm/tb/tb_soc_uvm_top.sv` | Top testbench khởi tạo `soc_top #(.PR_UART_CLKS_PER_BIT(16))`, `bind soc_sva`, nối `pin_if`/`tap_if` và gọi `run_test()` |
| `uvm/sim/{Makefile,sim.do,cov.do}` | Bộ lệnh biên dịch (`vlog -sv`), tối ưu (`vopt +acc +cover=bcesft`), chạy batch (`vsim -c -coverage`), gộp & xuất báo cáo (`vcover`) |
| `uvm/scripts/{push_to_vm2.sh,run_vm2.sh,pull_vm2_logs.sh,verify_uvm_evidence.sh,school_verify_flow.sh}` | Đồng bộ lên `vm2:~/RV32I`, kích hoạt mô phỏng từ xa, kéo log/báo cáo coverage về local (dùng `tar` pipe, **không** dùng `scp`), kiểm chứng bằng chứng thật offline và chạy luồng 1-lệnh khi lên trường |

## 2. Danh sách Testcase UVM

1. **`soc_full_selfcheck_test`** (`firmware/tests/soc_full_test.hex`):
   - Kiểm tra toàn bộ ISA RV32I, Dual-SRAM RMW, DMA, Mini-NPU 4×4 + Post-Proc, Timer, SPI 4-mode loopback, UART TX, HW CRC-32, Boot-Lock, Dual-Core SMP (`TEST 5B`: `HART_ID`, `SPINLOCK`, `MBOX_0TO1`/`MBOX_1TO0`, `MINSTRET1`), Stage 1 (`0xA55A`) → Watchdog Reset pulse (`o_wdt_rst`) → Stage 2 (`0xBEEF`).
   - Đọc và in hiệu năng `MCYCLE`, `MINSTRET0`, `MINSTRET1` và `Dual-Core CPI`.
2. **`soc_bootloader_test`** (`firmware/bootloader/bootloader.hex` + `app_update.hex`):
   - Phase A: Bơm byte nhiễu `!= 0x7F` + CRC32 sai 1 bit → xác nhận Bootloader từ chối bằng **NAK `0x15`**, không bật `BOOT_LOCK`, không chạy App.
   - Phase B: Payload nhỏ + CRC32 sai nhiều bit → xác nhận **NAK `0x15`**.
   - Phase C: Gửi `app_update.hex` + CRC32 chuẩn IEEE 802.3 → xác nhận **EOT `0x04`**, `BOOT_LOCK = 1`, `GPIO_OUT = 0xCAFE`, UART TX `"OK!"`.
3. **`soc_random_stress_test`** (đa-seed regression `301`, `302`, `303`):
   - Bao phủ toàn bộ bin độ dài `N` (nhỏ/vừa/lớn), lỗi CRC 1-bit/nhiều-bit, **Bootloader Sync Timeout** tự động nhảy vào App lưu sẵn tại `0x0000_0200`, cộng thêm lượt chạy full Dual-Core self-check và quét ngẫu nhiên GPIO input.
4. **`soc_cov_closure_test`** (`firmware/tests/soc_cov_closure.hex`, `seed=401`):
   - Đóng độ phủ toàn diện 8 covergroups (`98.29%`, `6/8` đạt `100%`), `11/11` SVA assertions, `4/4` cover directives và `39/39` FSM states kèm kích thích GPIO corner/random và UART RX glitch.

## 3. Quy trình chạy trên Server `vm2` (khi ở LAN trường `192.168.26.x`)

> **Lưu ý môi trường (cập nhật 2026-12-16):** Máy local hiện đã có **QuestaSim 2021.2_1 Full** (`/opt/questa_sim/questasim`, nạp qua `source ~/.local/bin/setup_eda_env`), đúng phiên bản server `vm2` và chạy đầy đủ UVM 1.1d, `randomize()`, `covergroup`, SVA, UCDB coverage. Có thể chạy trực tiếp ở local hoặc đồng bộ chạy regression trên `vm2` bằng các script dưới đây.

```bash
cd ~/Projects/1_Study/ChuyenDe_VM1/Final_Project_SoC_datdat

# Bước 1: Đẩy toàn bộ RTL + Firmware + SRAM model + UVM lên vm2:~/RV32I (dùng tar pipe, không dùng scp)
./uvm/scripts/push_to_vm2.sh

# Bước 2a: Chạy lẻ từng test kèm coverage
./uvm/scripts/run_vm2.sh full        coverage 101
./uvm/scripts/run_vm2.sh boot        coverage 202
./uvm/scripts/run_vm2.sh stress      coverage 301
./uvm/scripts/run_vm2.sh cov_closure coverage 401

# Bước 2b: Hoặc chạy trọn bộ Regression 6 lượt + tự động gộp UCDB & xuất báo cáo Coverage
./uvm/scripts/run_vm2.sh regress

# Bước 3: Kéo toàn bộ logs và báo cáo coverage (*.rpt) từ vm2 về máy local
./uvm/scripts/pull_vm2_logs.sh

# Bước 4: Kiểm tra & in bảng chứng minh chức năng trực tiếp từ log thật ở local
./uvm/scripts/verify_uvm_evidence.sh
# Hoặc chạy trọn gói 1 lệnh khi lên trường (--evidence | --live | --test <name> | --start-spec | --copy-prompt):
./uvm/scripts/school_verify_flow.sh --evidence
```

## 4. Chạy trực tiếp trên shell `vm2` (tùy chọn)

```bash
vm2
cd ~/RV32I/uvm
source env.sh
cd sim
make clean && make regress
cat cov/cov_summary.rpt
```

Sau khi chạy xong và kéo log về local (`uvm/sim/logs/` và `uvm/sim/cov/`), kiểm tra:
- `uvm/sim/logs/*_s*.log`: xác nhận `UVM_ERROR : 0`, `UVM_FATAL : 0`, và `[UVM TEST PASSED]`.
- `uvm/sim/cov/cov_summary.rpt`: tổng hợp Code Coverage (`bcesft`) + Functional Coverage (8 covergroups).
- `uvm/sim/cov/cov_func_details.rpt`: chi tiết từng bin & cross của 8 covergroups.
- `uvm/sim/cov/cov_assert_details.rpt`: trạng thái pass/fail và số lượt kích hoạt của 5 SVA properties.
