# IP Spec 03 — `sram_ctrl` (Dual-SRAM Controller with Sub-Word RMW)

- **RTL / Model files:** `rtl/mem/sram_ctrl.v`, `sim/sram_2k_macro.v` (hoặc `scripts/vivado_sram_2k_synth.v` cho tổng hợp Vivado)
- **Instances trong `soc_top`:** `u_isram_ctrl` (`0x0000_0000 – 0x0000_0FFF`, 4 KB) và `u_dsram_ctrl` (`0x0000_1000 – 0x0000_1FFF`, 4 KB)

## (a) Nhiệm vụ khối
Chuyển đổi giao thức bus hỗ trợ byte-enable (`i_be[3:0]`) sang hard macro SRAM đơn cổng `sram_2k_macro` (1024 word × 32-bit = 4 KB, `CEN`/`WEN` tích cực mức thấp, không có chân byte-enable). Đảm bảo hỗ trợ đủ các lệnh RV32I `lw/lh/lhu/lb/lbu/sw/sh/sb`.

## (b) Giao diện chân / bus chính

| Cổng | Hướng | Độ rộng | Mô tả |
|---|---|---:|---|
| `i_clk`, `i_resetn` | Input | 1, 1 | Xung nhịp hệ thống và hard reset tích cực thấp |
| `i_req`, `i_we` | Input | 1, 1 | Yêu cầu giao dịch và chiều truy cập (`0` = đọc, `1` = ghi) |
| `i_be` | Input | 4 | Byte-enable: `4'b1111` (word), `4'b0011`/`4'b1100` (halfword), `4'b0001..4'b1000` (byte) |
| `i_addr` | Input | 12 | Địa chỉ byte nội bộ trong bank 4 KB (dùng `i_addr[11:2]` làm địa chỉ word 10-bit cho macro) |
| `i_wdata` | Input | 32 | Dữ liệu ghi 32-bit |
| `o_rdata`, `o_ready` | Output | 32, 1 | Dữ liệu đọc về (hợp lệ ở `LP_RD_RSP`) và xung hoàn tất 1 chu kỳ |

## (c) Tín hiệu điều khiển macro cốt lõi
- `w_macro_cen`: bật (`CEN = 0`) tại `LP_IDLE && i_req` (đọc / ghi word / pha đọc RMW) và tại `LP_RMW_WR` (pha ghi lại từ đã trộn).
- `w_macro_wen`: ghi (`WEN = 0`) khi `LP_IDLE && i_req && (i_we && i_be == 4'b1111)` hoặc khi `reg_state == LP_RMW_WR`.
- Bộ trộn byte tổ hợp `p_merge`: giữ nguyên các làn byte có `reg_be[k] == 0` từ `w_macro_q` và thay các làn byte có `reg_be[k] == 1` bằng `reg_wdata`.

## (d) Cơ chế hoạt động / FSM (5 trạng thái)
- **Đọc word (2 chu kỳ):** `LP_IDLE` (phát đọc macro) → `LP_RD_RSP` (`o_ready = 1`, xuất `o_rdata = w_macro_q`) → `LP_IDLE`.
- **Ghi word `i_be == 4'b1111` (2 chu kỳ):** `LP_IDLE` (phát ghi macro) → `LP_WR_RSP` (`o_ready = 1`) → `LP_IDLE`.
- **Ghi lẻ byte / halfword `i_be != 4'b1111` (4 chu kỳ RMW):**
  `LP_IDLE` (đọc word cũ) → `LP_RMW_MRG` (trộn làn byte vào `reg_mdata`) → `LP_RMW_WR` (ghi word đã trộn vào macro) → `LP_WR_RSP` (`o_ready = 1`) → `LP_IDLE`.

## (e) Checklist kiểm chứng gọn (Happy Case + Corner Cases)

| Loại | Kịch bản kiểm chứng | Covergroup / SVA / Test thật |
|---|---|---|
| **Happy Case** | Đọc/ghi word 32-bit (`lw`/`sw`, `i_be = 4'b1111`) liên tiếp trên cả I-SRAM và D-SRAM, kiểm tra bảo toàn dữ liệu. | `cg_sram_rmw` (`cp_bank` 2/2, `read_acc`, `word_wr`) · `soc_full_selfcheck_test` |
| **Corner 1** | Ghi lẻ đủ 4 làn byte (`sb`: `be = 0001, 0010, 0100, 1000`) và 2 nửa word (`sh`: `be = 0011, 1100`) trên cả D-SRAM (`0x1400`) lẫn vùng App I-SRAM (`0x0E00`), kiểm tra không làm hỏng các byte lân cận. | `cg_sram_rmw` (`cp_access_type` 8/8) · `soc_cov_closure_test`, `soc_full_selfcheck_test` |
| **Corner 2** | Tranh chấp RMW D-Bus với CPU I-Fetch trên I-SRAM (`isram_if_dbus`) và truy cập D-SRAM song song với I-Fetch (`dsram_par_if`). | `cg_sram_rmw` (`cp_contention` 3/3, `cx_bank_acc_contend` 28/32; 4 bin căn pha chu kỳ thứ 4 D-SRAM với `LP_IS_IMEM1` đã ghi nhận) · `soc_cov_closure_test` |
| **Corner 3** | Phủ toàn bộ 5 trạng thái FSM của `u_isram_ctrl` và `u_dsram_ctrl`. | Code/FSM coverage: `u_isram_ctrl` & `u_dsram_ctrl` FSM States `100%` |
