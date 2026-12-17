# IP Spec 04 — Mini-NPU (`accel_wrapper` + `accelerator_top` + `pe`)

- **RTL files:** `rtl/accel/accel_wrapper.v`, `rtl/accel/accelerator_top.v`, `rtl/accel/pe.v`
- **Instance & Địa chỉ:** `u_accel` · Base `0x1000_0000 – 0x1000_00FF`

## (a) Nhiệm vụ khối
Bộ tăng tốc nhân ma trận phần cứng $C_{4\times 4} = A_{4\times 4} \times B_{4\times 4}$ với phần tử có dấu `INT8` ($[-128, 127]$), tích lũy 20-bit có dấu (`INT20`) trên mảng Systolic 4×4 (16 `pe`), tích hợp nạp đóng gói 4 byte/word thân thiện DMA (`A_PACK`/`B_PACK`) và tầng hậu xử lý phần cứng **ReLU → dịch phải số học (`>>> shift`) → bão hòa INT8 (`Clamp8`)**.

## (b) Giao diện chân / bus chính

| Cổng (`accel_wrapper`) | Hướng | Độ rộng | Mô tả |
|---|---|---:|---|
| `i_clk`, `i_resetn` | Input | 1, 1 | Xung nhịp 100 MHz và hard reset tích cực thấp |
| `i_req`, `i_we`, `i_addr`, `i_wdata` | Input | 1, 1, 8, 32 | Giao diện MMIO word 32-bit (dùng `i_addr[5:2]` chọn 12 thanh ghi) |
| `o_rdata`, `o_ready` | Output | 32, 1 | Dữ liệu đọc về và sẵn sàng 1 chu kỳ (`o_ready = i_req`) |

## (c) Bảng thanh ghi MMIO (`0x1000_0000`)

| Offset | Tên | Quyền | Bit-field cốt lõi |
|---|---|---|---|
| `0x00` | `CTRL` | W | `[0]` `start` (W1P khi `IDLE`: xóa acc rồi chạy), `[1]` `clear` (W1P) |
| `0x04` | `STATUS` | R | `[0]` `busy`, `[1]` `done` (sticky — **tự xóa khi đọc `STATUS`** hoặc khi `start`) |
| `0x08` / `0x0C` | `A_IDX` / `A_DATA` | RW | `[3:0]` chỉ số `0..15` (`row*4+col`); ghi `A_DATA[7:0]` tự tăng `A_IDX += 1` |
| `0x10` / `0x14` | `B_IDX` / `B_DATA` | RW | `[3:0]` chỉ số `0..15`; ghi `B_DATA[7:0]` tự tăng `B_IDX += 1` |
| `0x18` / `0x1C` | `R_IDX` / `R_DATA` | RW / R | `[1:0]` `row`, `[3:2]` `col`; `R_DATA` = sign-extend 20-bit → 32-bit của `C[row][col]` |
| `0x20` / `0x24` | `POST_CFG` / `R_POST` | RW / R | `[0]` `relu_en`, `[4:1]` `shift` (`0..15`), `[5]` `clamp8_en`; `R_POST` = kết quả sau hậu xử lý |
| `0x28` / `0x2C` | `A_PACK` / `B_PACK` | W | Ghi 4 phần tử 1 hàng `{[3],[2],[1],[0]}`, tự tăng `A_IDX` / `B_IDX` thêm `4` |

## (d) Cơ chế hoạt động / FSM
- **FSM điều phối (`reg_state`):** `LP_ST_IDLE` → `LP_ST_CLEAR` (phát `reg_clear=1` 1 chu kỳ) → `LP_ST_START` (phát `reg_start=1` 1 chu kỳ) → `LP_ST_RUN` (chờ sườn lên `w_accel_done`, dựng `reg_done_sticky=1`) → `LP_ST_IDLE`.
- **Skewing đường chéo Systolic:** Hàng $i$ của $A$ đi vào ở `reg_step = i + k`, cột $j$ của $B$ đi vào ở `reg_step = j + k` ($k=0..3$) để `A[i][k]` và `B[k][j]` gặp nhau đúng chu kỳ tại `PE(i,j)`.
- **Đường hậu xử lý tổ hợp:** `w_post_relu` → `w_post_shift = w_post_relu >>> reg_shift` → `w_post_clamp` (kẹp trong `[-128, 127]` khi `clamp8_en = 1`).

## (e) Checklist kiểm chứng gọn (Happy Case + Corner Cases)

| Loại | Kịch bản kiểm chứng | Covergroup / SVA / Test thật |
|---|---|---|
| **Happy Case** | Nạp $A, B$ qua DMA `A_PACK`/`B_PACK`, chạy nhân ma trận 4×4 và đối chiếu 16/16 phần tử `R_DATA` & `R_POST` với mô hình tham chiếu trong `soc_scoreboard`. | `cg_npu_post` (`dma_pack`, `cp_relu_en`, `cp_clamp8_en`) · `soc_full_selfcheck_test` |
| **Corner 1** | Nạp phần tử lẻ qua `A_DATA`/`B_DATA` với các giá trị biên `INT8` (`-128`, âm, `0`, dương, `+127`). | `cg_npu_post` (`cp_elem_val` 5/5, `cp_load_path` 2/2) · `soc_cov_closure_test` |
| **Corner 2** | Kiểm tra đủ 20 tổ hợp hậu xử lý (`relu_en × clamp8_en × 5 miền dấu/tràn`): âm underflow (`<-128`), âm trong ngưỡng, `0`, dương trong ngưỡng, dương overflow (`>127`) cùng `shift = 0`, `1..4`, `5..15`. | `cg_npu_post` (`cp_shift` 3/3, `cp_acc_sign` 5/5, `cx_post_sign` 20/20 = `100%`) · `soc_cov_closure_test` |
| **Corner 3** | Cờ `STATUS.done` sticky tự xóa đúng sau khi đọc `STATUS`, và ghi `CTRL.start` khi đang `RUN` bị bỏ qua an toàn. | `soc_full_selfcheck_test`, `soc_cov_closure_test` |
