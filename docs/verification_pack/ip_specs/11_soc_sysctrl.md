# IP Spec 11 — `soc_sysctrl` (Security, Watchdog, Perf & Dual-Core SMP Control)

- **RTL file:** `rtl/periph/soc_sysctrl.v`
- **Instance & Địa chỉ:** `u_sysctrl` · Base `0x2000_0500 – 0x2000_05FF`

## (a) Nhiệm vụ khối
Khối điều khiển hệ thống trung tâm đảm nhiệm 4 nhóm chức năng trọng yếu của SoC:
1. **An toàn khởi động (`BOOT_LOCK`):** Khóa ghi một chiều vùng Boot I-SRAM `0x0000_0000–0x0000_01FF` và chốt cờ vi phạm `boot_viol`.
2. **Watchdog Timer (WDT):** Giám sát treo phần mềm; khi hết hạn phát xung `o_wdt_rst` đúng 1 chu kỳ, park CPU1 (`core1_en = 0`) và xóa trạng thái IPC.
3. **Bộ đếm hiệu năng phần cứng:** `MCYCLE_LO`, `MINSTRET_LO` (CPU0), `MINSTRET1_LO` (CPU1) và `SOC_ID` (`0x564D_3102`).
4. **Điều khiển & đồng bộ Dual-Core:** `HART_ID`, `CORE1_CTRL`, `CORE1_BOOT_PC`, khóa nguyên tử `SPINLOCK`, và hộp thư 2 chiều `MBOX_0TO1` / `MBOX_1TO0`.

## (b) Giao diện chân / bus chính

| Cổng | Hướng | Độ rộng | Mô tả |
|---|---|---:|---|
| `i_clk`, `i_resetn` | Input | 1, 1 | Xung nhịp 100 MHz và hard reset tích cực thấp |
| `i_req`, `i_we`, `i_addr[5:0]`, `i_wdata[31:0]`, `i_master_id[1:0]`, `o_rdata`, `o_ready` | In / Out | MMIO | Cổng MMIO kèm sideband `i_master_id` (`0=CPU0`, `1=CPU1`, `2=DMA`) từ `soc_bus` |
| `i_boot_lock_viol`, `i_instr_retired`, `i_instr_retired1` | Input | 1×3 | Tín hiệu vi phạm boot-lock từ `soc_bus` và xung retire từ `u_cpu0`, `u_cpu1` |
| `o_boot_lock`, `o_wdt_rst`, `o_core1_rst`, `o_core1_boot_pc[31:0]` | Output | 1, 1, 1, 32 | Điều khiển khóa boot, reset WDT 1 chu kỳ, reset mềm và vector khởi chạy của CPU1 |

## (c) Bảng thanh ghi MMIO (`0x2000_0500`)

| Offset | Tên | Quyền | Bit-field cốt lõi |
|---|---|---|---|
| `0x00` | `BOOT_LOCK` | RW1S / R | `[0]` `lock` (chỉ mở khi hard reset), `[1]` `boot_viol` (RO sticky) |
| `0x04`–`0x10` | `WDT_CTRL/LOAD/KICK/CNT` | RW/W1C/W/R | `CTRL[0]` `en`, `CTRL[1]` `expired` (W1C); ghi `0x5A5A_A5A5` vào `KICK` để reload `CNT <= LOAD` |
| `0x14`–`0x20` | `PERF_CTRL`, `MCYCLE`, `MINSTRET`, `SOC_ID` | RW / R | `PERF_CTRL[0]` `en` (rst=`1`), `[1]` `clear` (W1P); `SOC_ID = 0x564D_3102` |
| `0x24` | `HART_ID` | R | `[1:0]` trả `i_master_id` (`0=CPU0`, `1=CPU1`, `2=DMA`) |
| `0x28` / `0x2C` | `CORE1_CTRL` / `CORE1_BOOT_PC` | RW / R | `[0]` `core1_en` (rst=`0`), `[1]` `core1_rst_pulse` (W1P), `[2]` `spinlock_locked`, `[4:3]` `owner`, `[5:6]` `mbox_valid`; `BOOT_PC` là địa chỉ khởi chạy CPU1 |
| `0x30` | `SPINLOCK` | R / W | **Đọc**: Test-and-Set nguyên tử (`0`=vừa chiếm được, `1`=đang bận). **Ghi `0`**: nhả khóa |
| `0x34` / `0x38` | `MBOX_0TO1` / `MBOX_1TO0` | RW | Ghi dựng cờ `valid=1`; **chỉ Core đích đọc** (`CPU1` đọc `0TO1`, `CPU0` đọc `1TO0`) mới tự xóa `valid` |
| `0x3C` | `MINSTRET1_LO` | R | Bộ đếm lệnh hoàn tất của **CPU1** |

## (d) Cơ chế hoạt động / Quy tắc ưu tiên
- `o_core1_rst = o_wdt_rst || !reg_core1_en || reg_core1_rst_pulse`: mặc định sau reset CPU1 bị cô lập hoàn toàn.
- Khi `reg_wdt_en && reg_wdt_cnt == 0`: sự kiện hết hạn WDT có **ưu tiên cao hơn ghi MMIO cùng chu kỳ**, phát `o_wdt_rst = 1` đúng 1 chu kỳ, dựng `reg_wdt_expired = 1`, tắt `reg_wdt_en = 0`, park `reg_core1_en = 0`, xóa `spinlock`/`mbox_valid`.
- Trong chu kỳ `o_wdt_rst == 1`, mọi đọc/ghi có side-effect (`SPINLOCK`, `MBOX`) đều bị chặn để tránh giao dịch pipelined trước WDT làm bẩn trạng thái mới.

## (e) Checklist kiểm chứng gọn (Happy Case + Corner Cases)

| Loại | Kịch bản kiểm chứng | Covergroup / SVA / Test thật |
|---|---|---|
| **Happy Case** | Đọc `SOC_ID`, nạp `CORE1_BOOT_PC`, thả `CPU1`, trao đổi dữ liệu 2 chiều qua `MBOX_0TO1`/`MBOX_1TO0`, đồng bộ bằng `SPINLOCK`, và đo `MCYCLE`/`MINSTRET0`/`MINSTRET1`. | `cg_dualcore_smp` (`34/34` bins = `100%`) · `soc_full_selfcheck_test` (TEST 5B) |
| **Corner 1** | **Boot-Lock một chiều:** ghi `0` không mở được khóa; ghi vào vùng Boot `0x000..0x1FF` khi locked bị chặn và dựng `boot_viol = 1`; ghi vùng App `0x200..0xFFF` vẫn hợp lệ. | `cg_security_wdt` (`cx_lock_region` 6/6), `ast_boot_lock_sticky`, `ast_boot_lock_no_isram_we`, `ast_boot_lock_immutability` |
| **Corner 2** | **Watchdog:** kick đúng key `0x5A5A_A5A5` vs kick sai key (không reload); để WDT hết hạn kiểm tra xung `o_wdt_rst` đúng 1 chu kỳ, park `core1_en = 0` và xóa `wdt_expired` bằng W1C. | `cg_security_wdt` (`cp_wdt_event` 4/4 = `100%`), `ast_wdt_one_cycle_pulse_and_park_core1`, `ast_wdt_pulse_max_one_cycle`, `cov_wdt_rst_pulse` |
| **Corner 3** | **SMP Edge Cases:** `SPINLOCK` tranh chấp trả `1` (busy), Core nguồn tự đọc lại Mailbox **không** xóa cờ valid (`mbox*_rd_noclr`), `HART_ID` đọc từ DMA trả `2`, và `core1_rst_pulse` reset mềm riêng CPU1. | `cg_dualcore_smp` (`cp_hart_id_rd`, `cp_core1_ctrl`, `cp_spinlock_op`, `cp_mbox_op` 100%), `ast_core1_reset_isolation` |
