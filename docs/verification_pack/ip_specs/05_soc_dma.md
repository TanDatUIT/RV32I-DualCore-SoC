# IP Spec 05 — `soc_dma` (Single-Channel 32-bit Word DMA Engine)

- **RTL file:** `rtl/dma/soc_dma.v`
- **Instance & Địa chỉ:** `u_dma` · Base `0x1000_0100 – 0x1000_01FF` (Master ID = `2'd2` trên `soc_bus`)

## (a) Nhiệm vụ khối
Thực hiện sao chép khối dữ liệu 32-bit word giữa D-SRAM, I-SRAM (vùng hợp lệ), Mini-NPU (`A_PACK`/`B_PACK`) và ngoại vi MMIO mà không cần CPU chép từng từ. Hỗ trợ 4 chế độ tăng địa chỉ (`src_inc × dst_inc`) và hủy burst an toàn khi có `i_soft_rst` từ Watchdog.

## (b) Giao diện chân / bus chính

| Cổng | Hướng | Độ rộng | Mô tả |
|---|---|---:|---|
| `i_clk`, `i_resetn`, `i_soft_rst` | Input | 1, 1, 1 | Xung nhịp, hard reset và soft-reset từ `o_wdt_rst` |
| `i_req`, `i_we`, `i_addr[7:0]`, `i_wdata[31:0]`, `o_rdata`, `o_ready` | In / Out | MMIO | Cổng cấu hình Slave (`o_ready = i_req`, chỉ nhận ghi khi `!w_busy`) |
| `o_dma_req`, `o_dma_we`, `o_dma_be[3:0]`, `o_dma_addr[31:0]`, `o_dma_wdata[31:0]` | Output | Master | Cổng chủ đọc/ghi word 32-bit (`o_dma_be` luôn `4'b1111`, ép căn chẵn `[1:0] = 2'b00`) |
| `i_dma_rdata[31:0]`, `i_dma_ready` | Input | Master | Dữ liệu đọc về và tín hiệu hoàn tất từ `soc_bus` |

## (c) Bảng thanh ghi MMIO (`0x1000_0100`)

| Offset | Tên | Quyền | Bit-field & Reset |
|---|---|---|---|
| `0x00` | `CTRL` | RW | `[0]` `start` (W1P), `[1]` `src_inc` (rst=`1`), `[2]` `dst_inc` (rst=`1`) |
| `0x04` | `STATUS` | R | `[0]` `busy`, `[1]` `done` (sticky — tự xóa khi đọc `STATUS` hoặc `start`) |
| `0x08` | `SRC_ADDR` | RW | `[31:0]` địa chỉ nguồn (ép `[1:0]=00`) |
| `0x0C` | `DST_ADDR` | RW | `[31:0]` địa chỉ đích (ép `[1:0]=00`) |
| `0x10` | `LEN_WORDS` | RW | `[9:0]` số word 32-bit cần truyền (`0..1023`) |

## (d) Cơ chế hoạt động / FSM (3 trạng thái)
- `LP_ST_IDLE`: Khi CPU ghi `CTRL[0] = 1`:
  - Nếu `LEN_WORDS == 0`: dựng ngay `reg_done <= 1'b1`, không phát giao dịch bus.
  - Nếu `LEN_WORDS > 0`: chốt `reg_cur_src/dst/rem` và chuyển `LP_ST_RD`.
- `LP_ST_RD`: Phát đọc tại `reg_cur_src`; khi `i_dma_ready = 1`, lưu vào `reg_buf`, cộng `4` vào `reg_cur_src` (nếu `src_inc=1`) và chuyển `LP_ST_WR`.
- `LP_ST_WR`: Phát ghi `reg_buf` tới `reg_cur_dst`; khi `i_dma_ready = 1`, cộng `4` vào `reg_cur_dst` (nếu `dst_inc=1`), giảm `reg_rem`. Nếu `reg_rem == 1` thì dựng `reg_done <= 1` về `IDLE`, ngược lại quay về `LP_ST_RD`.
- **Bảo vệ:** `i_soft_rst = 1` hạ ngay `o_dma_req` và đưa FSM về `IDLE`; `soc_bus` chặn DMA tự đọc/ghi `0x1000_01xx`.

## (e) Checklist kiểm chứng gọn (Happy Case + Corner Cases)

| Loại | Kịch bản kiểm chứng | Covergroup / SVA / Test thật |
|---|---|---|
| **Happy Case** | DMA copy SRAM→SRAM (`both_inc`) và SRAM→NPU `A_PACK`/`B_PACK` (`src_inc=1, dst_inc=0, len=4`), kiểm tra toàn vẹn dữ liệu đích. | `cg_dma_bus`, `soc_full_selfcheck_test` |
| **Corner 1** | Phủ đủ 4 chế độ `inc_mode` (`00, 01, 10, 11`) × 5 ngưỡng độ dài (`len = 0, 1, 2..3/5..15, 4, >=16`), đặc biệt `LEN_WORDS = 0` báo `done=1` ngay không phát `o_dma_req`. | `cg_dma_bus` (`cp_inc_mode` 4/4, `cp_len_bin` 5/5) · `soc_cov_closure_test` |
| **Corner 2** | Tranh chấp đồng thời giữa DMA burst và CPU0/CPU1 D-Bus (cả 2-way và 3-way) — xác minh ổn định bắt tay và công bằng Round-Robin. | `cg_dma_bus` (`cx_dma_cross` 36/36 = `100%`), `ast_dmem_dma_handshake_stability`, `ast_rr_zero_starvation`, `cov_rr_3way_contend` |
| **Corner 3** | Đọc `HART_ID` từ DMA (`2'd2`) và xác nhận hủy burst sạch khi có `o_wdt_rst`. | `cg_dualcore_smp` (`cp_hart_id_rd.dma`), `ast_soft_rst_suppress_orphan_ready` · `soc_cov_closure_test` |
