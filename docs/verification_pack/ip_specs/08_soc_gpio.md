# IP Spec 08 — `soc_gpio` (16-bit General-Purpose I/O)

- **RTL file:** `rtl/periph/soc_gpio.v`
- **Instance & Địa chỉ:** `u_gpio` · Base `0x2000_0200 – 0x2000_02FF`

## (a) Nhiệm vụ khối
Cung cấp 16 chân xuất/nhập số tổng quát có thanh ghi điều khiển hướng `OE` (Output Enable) độc lập theo từng bit và bộ đồng bộ hóa 2 tầng Flip-Flop (`reg_gpio_in_sync1/2`) cho ngõ vào `i_gpio_in` nhằm tránh hiện tượng metastability khi giao tiếp tín hiệu ngoại vi. Trong hệ thống, `o_gpio_out` còn được dùng làm chữ ký trạng thái self-check (`0xA55A`, `0xBEEF`, `0xCAFE`).

## (b) Giao diện chân / bus chính

| Cổng | Hướng | Độ rộng | Mô tả |
|---|---|---:|---|
| `i_clk`, `i_resetn` | Input | 1, 1 | Xung nhịp 100 MHz và hard reset tích cực thấp |
| `i_req`, `i_we`, `i_addr[4:0]`, `i_wdata[31:0]`, `o_rdata`, `o_ready` | In / Out | MMIO | Giao diện MMIO word 32-bit (`o_ready = i_req`) |
| `i_gpio_in` | Input | 16 | Mức logic ngõ vào vật lý (đưa qua 2-FF synchronizer) |
| `o_gpio_out`, `o_gpio_oe` | Output | 16, 16 | Ngõ ra dữ liệu và tín hiệu cho phép xuất (reset = `16'h0000`) |

## (c) Bảng thanh ghi MMIO (`0x2000_0200`)

| Offset | Tên | Quyền | Bit-field & Reset |
|---|---|---|---|
| `0x00` | `DATA_IN` | R | `[15:0]` đọc `reg_gpio_in_sync2` (trễ 2 chu kỳ `i_clk` so với chân `i_gpio_in`; ghi vào `0x00` bị bỏ qua) |
| `0x04` | `DATA_OUT` | RW | `[15:0]` cập nhật trực tiếp `o_gpio_out` (rst=`0x0000`) |
| `0x08` | `OE` | RW | `[15:0]` cập nhật trực tiếp `o_gpio_oe` (rst=`0x0000`) |

## (d) Cơ chế hoạt động / Bắt tay
- Phản hồi bus hoàn tất trong 1 chu kỳ (`o_ready = i_req`).
- Tại mỗi sườn lên `i_clk`: `reg_gpio_in_sync1 <= i_gpio_in; reg_gpio_in_sync2 <= reg_gpio_in_sync1;` chạy liên tục độc lập với giao dịch MMIO.
- Bit `[31:16]` khi đọc luôn trả về `0`; khi ghi chỉ lấy `i_wdata[15:0]`.

## (e) Checklist kiểm chứng gọn (Happy Case + Corner Cases)

| Loại | Kịch bản kiểm chứng | Covergroup / SVA / Test thật |
|---|---|---|
| **Happy Case** | Cấu hình `OE = 0xFFFF`, xuất các mẫu `DATA_OUT` (`0xA55A`, `0xBEEF`, `0xCAFE`) và kiểm tra `gpio_agent` + `soc_scoreboard` bắt đúng `o_gpio_out`/`o_gpio_oe`. | `soc_full_selfcheck_test`, `soc_bootloader_test` (`u_gpio` Statements `100%`, Branches `100%`) |
| **Corner 1** | Kích các mẫu biên và ngẫu nhiên trên `i_gpio_in` (`0x0000`, `0xFFFF`, `0xA5A5`, `0x5A5A`, random) và xác nhận `DATA_IN` phản ánh đúng sau độ trễ 2-FF. | `soc_random_stress_test`, `soc_cov_closure_test` (`gpio_stimulus_seq`) |
| **Corner 2** | Ghi thử vào `DATA_IN` (`0x00`, read-only) bị bỏ qua an toàn, không ảnh hưởng `DATA_OUT`/`OE`. | `soc_cov_closure_test` |
