# IP Spec 02 — `soc_bus` (Dual-Channel Harvard Interconnect & Arbiter)

- **RTL file:** `rtl/bus/soc_bus.v`
- **Instance trong `soc_top`:** `u_bus`

## (a) Nhiệm vụ khối
Kết nối 5 cổng master (I-Fetch CPU0, I-Fetch CPU1, D-Bus CPU0, D-Bus CPU1, DMA Master) tới 10 slave theo kiến trúc 2 kênh độc lập:
- **Channel 1 (I-SRAM fast path):** Trọng tài Round-Robin cho CPU0/CPU1 I-Fetch, nhường kênh sạch cho D-Bus khi truy cập I-SRAM.
- **Channel 2 (Data/MMIO):** Trọng tài Round-Robin công bằng 3 master (`CPU0 = 0`, `CPU1 = 1`, `DMA = 2`), giải mã địa chỉ, bảo vệ vùng Boot (`BOOT_LOCK`), chặn DMA tự ghi thanh ghi cấu hình của chính nó, và triệt xung `ready` mồ côi khi có soft-reset.

## (b) Giao diện chân / bus chính

| Nhóm cổng | Hướng | Mô tả |
|---|---|---|
| `i_clk`, `i_resetn`, `i_cpu0_soft_rst`, `i_cpu1_soft_rst`, `i_dma_soft_rst` | Input | Xung nhịp, hard reset và soft-reset riêng cho từng master |
| `i_imem0_*` / `o_imem0_*`, `i_imem1_*` / `o_imem1_*` | In / Out | 2 cổng nạp lệnh từ CPU0 & CPU1 |
| `i_dmem0_*`, `i_dmem1_*`, `i_dma_*` (kèm `o_*_rdata`, `o_*_ready`) | In / Out | 3 cổng Data/MMIO master (`req`, `we`, `be[3:0]`, `addr[31:0]`, `wdata[31:0]`) |
| `i_boot_lock`, `o_boot_lock_viol` | In / Out | Khóa vùng boot `0x000..0x1FF` và xung báo vi phạm gửi về `soc_sysctrl` |
| 10 cổng slave (`o_isram_*`, `o_dsram_*`, `o_accel_*`, `o_dmacfg_*`, `o_timer_*`, `o_uart_*`, `o_gpio_*`, `o_crc_*`, `o_spi_*`, `o_sys_*` + `o_sys_master_id[1:0]`) | Out / In | Giao diện valid/ready tới 2 SRAM (có `be[3:0]`) và 8 slave MMIO |

## (c) Giải mã địa chỉ & Quy tắc bảo vệ cốt lõi
- **Decode:** `reg_d_addr[31:12] == 20'h00000` (I-SRAM), `20'h00001` (D-SRAM); `reg_d_addr[31:8] == 24'h100000..100001` (NPU, DMA), `24'h200000..200005` (Timer, UART, GPIO, CRC32, SPI, SysCtrl). Địa chỉ ngoài bảng (`w_sel_none`) hoàn tất an toàn trả `0x0000_0000` không treo bus.
- **Boot-Lock (`w_boot_prot_hit`):** Khi `i_boot_lock && reg_d_we && w_sel_isram && (reg_d_addr[11:9] == 3'b000)` → không phát `o_isram_we`, dựng `o_boot_lock_viol` ở chu kỳ tiếp theo và kết thúc giao dịch an toàn.
- **DMA Self-Access Guard (`w_dma_self_hit`):** Chặn mọi giao dịch `w_sel_dmacfg && (reg_d_master == LP_M_DMA)`.
- **Sideband Master ID:** `o_sys_master_id` truyền `reg_d_master` (`0/1/2`) vào `soc_sysctrl` để phục vụ `HART_ID`, `SPINLOCK` và `MBOX`.

## (d) Cơ chế hoạt động / FSM
- **FSM Channel 1 (`reg_isram_state`):** `LP_IS_IDLE` → `LP_IS_DBUS` (ưu tiên khi D-Bus cần I-SRAM và không vi phạm boot-lock) hoặc `LP_IS_IMEM0` / `LP_IS_IMEM1` (xoay vòng bằng `reg_imem_rr`).
- **FSM Channel 2 (`reg_d_state`):** `LP_D_IDLE` (chọn master theo `reg_d_rr_ptr`, xoay `CPU0 -> CPU1 -> DMA -> CPU0`) → `LP_D_WAIT` (phát `req` tới slave, đợi `ready`) → `LP_D_RESP` (trả `o_*_ready` + `rdata` 1 chu kỳ về đúng master).
- **Chống treo bus khi soft-reset:** Cờ `reg_isram_drop` / `reg_d_drop` ngăn xung `ready` mồ côi rò về master đang reset nhưng vẫn đợi slave hoàn tất rồi mới quay về `IDLE`.

## (e) Checklist kiểm chứng gọn (Happy Case + Corner Cases)

| Loại | Kịch bản kiểm chứng | Covergroup / SVA / Test thật |
|---|---|---|
| **Happy Case** | Giải mã đúng cả 10 slave, truyền sideband `o_sys_master_id` (`0/1/2`) và chạy song song CPU I-Fetch (I-SRAM) với D-Bus truy cập D-SRAM/MMIO. | `cg_dualcore_smp` (`cp_hart_id_rd` 3/3, `cp_master_id` 3/3), `cg_sram_rmw` · `soc_full_selfcheck_test` |
| **Corner 1** | Tranh chấp 3 master đồng thời (`CPU0 + CPU1 + DMA` trên D-Bus) và tranh chấp 2 core fetch I-SRAM — không bỏ đói master nào (≤ 2 lượt chờ liên tiếp). | `ast_rr_zero_starvation`, `cov_rr_2way_cpu_contend`, `cov_rr_3way_contend`, `cg_dualcore_smp` (`cp_dbus_3way`, `cp_ifetch_contend`, `cx_smp` 6/6) |
| **Corner 2** | Ghi vào vùng Boot `0x000..0x1FF` khi `BOOT_LOCK = 1` bị chặn tuyệt đối, không bật `o_isram_we` và dựng `o_boot_lock_viol`; ghi vùng App `0x200..0xFFF` vẫn hợp lệ. | `ast_boot_lock_no_isram_we`, `ast_boot_lock_immutability`, `cov_boot_lock_viol`, `cg_security_wdt` (`cx_lock_region` 6/6) |
| **Corner 3** | Triệt xung `ready` mồ côi khi `wdt_rst` hoặc `core1_rst` xảy ra giữa giao dịch. | `ast_soft_rst_suppress_orphan_ready` · `soc_full_selfcheck_test`, `soc_cov_closure_test` |
