# IP Spec 06 — `soc_uart` (8-N-1 UART Transceiver)

- **RTL file:** `rtl/periph/soc_uart.v`
- **Instance & Địa chỉ:** `u_uart` · Base `0x2000_0100 – 0x2000_01FF`
- **Parameter:** `PR_CLKS_PER_BIT` (mặc định `868` cho 115200 baud @ 100 MHz; UVM dùng `16`)

## (a) Nhiệm vụ khối
Cung cấp kênh truyền thông nối tiếp không đồng bộ **8-N-1** (1 start bit mức 0, 8 bit dữ liệu LSB-first, 1 stop bit mức 1) phục vụ cả nạp firmware qua **UART Secure Bootloader** lẫn xuất log kiểm tra từ ứng dụng. Ngõ vào `i_uart_rxd` có bộ đồng bộ 3-FF và mạch lọc xung nhiễu (glitch rejection) tại giữa start bit.

## (b) Giao diện chân / bus chính

| Cổng | Hướng | Độ rộng | Mô tả |
|---|---|---:|---|
| `i_clk`, `i_resetn` | Input | 1, 1 | Xung nhịp và hard reset tích cực thấp |
| `i_req`, `i_we`, `i_addr[4:0]`, `i_wdata[31:0]`, `o_rdata`, `o_ready` | In / Out | MMIO | Giao diện MMIO word 32-bit (`o_ready = i_req`) |
| `i_uart_rxd` | Input | 1 | Đường thu serial (idle = `1`, đi qua 3-FF `reg_rxd_sync[2:0]`) |
| `o_uart_txd` | Output | 1 | Đường phát serial (reset/disabled/idle = `1`) |

## (c) Bảng thanh ghi MMIO (`0x2000_0100`)

| Offset | Tên | Quyền | Bit-field & Hành vi |
|---|---|---|---|
| `0x00` | `TXDATA` | W | `[7:0]` byte cần phát; nhận ghi khi `CTRL.en = 1` và `TX` đang `IDLE` |
| `0x04` | `RXDATA` | R | `[7:0]` byte thu mới nhất; **đọc `RXDATA` tự xóa cờ `STATUS.rx_valid`** |
| `0x08` | `STATUS` | R | `[0]` `tx_busy`, `[1]` `rx_valid` |
| `0x0C` | `CTRL` | RW | `[0]` `en` (rst=`0`; khi `en = 0`, TX/RX về `IDLE`, `o_uart_txd <= 1`) |

## (d) Cơ chế hoạt động / FSM
- **TX FSM (`reg_tx_state`):** `LP_TX_IDLE` (kéo start bit `0`, nạp `reg_tx_shift = {1'b1, data[7:0], 1'b0}`) → `LP_TX_DATA` (dịch từng bit mỗi `PR_CLKS_PER_BIT` chu kỳ tới `bit 9` là stop bit) → `LP_TX_STOP` (giữ đủ 1 bit-time stop bit mức `1`, hạ `tx_busy`) → `LP_TX_IDLE`.
- **RX FSM (`reg_rx_state`):** `LP_RX_IDLE` (phát hiện `reg_rxd_sync[2] == 0`) → `LP_RX_START` (đợi `PR_CLKS_PER_BIT / 2` chu kỳ để lấy mẫu giữa start bit; nếu đường dây trở lại `1` thì xác định là **glitch** và quay về `LP_RX_IDLE`) → `LP_RX_DATA` (lấy mẫu 8 bit LSB-first mỗi `PR_CLKS_PER_BIT` chu kỳ) → `LP_RX_STOP` (chốt `reg_rx_data`, dựng `reg_rx_valid = 1`) → `LP_RX_IDLE`.

## (e) Checklist kiểm chứng gọn (Happy Case + Corner Cases)

| Loại | Kịch bản kiểm chứng | Covergroup / SVA / Test thật |
|---|---|---|
| **Happy Case** | Phát chuỗi ASCII qua `TXDATA` (vd `"OK!"`, phản hồi Bootloader `'y'`, `ACK`, `EOT`) và thu khung 8-N-1 hợp lệ (`0x7F`, `0xA5`, `0x5A`) với `uart_agent` + `soc_scoreboard`. | `cg_uart_boot` (`valid_sync`, `pass`), `soc_full_selfcheck_test`, `soc_bootloader_test` |
| **Corner 1** | Xung nhiễu ngắn (glitch < 0.5 bit-time) trên `i_uart_rxd` bị lọc sạch ở `LP_RX_START` quay về `LP_RX_IDLE`, không tạo byte giả (`rx_valid = 0`). | FSM Transition `LP_RX_START -> LP_RX_IDLE` (`soc_cov_closure_test`) |
| **Corner 2** | Giao thức Bootloader nhận byte nhiễu `!= 0x7F`, sai CRC 1-bit / nhiều bit (trả `NAK 0x15`) và Sync Timeout (nhảy thẳng vào App tại `0x0000_0200`). | `cg_uart_boot` (`19/19` bins = `100%`, `cx_len_x_crc` `9/9`) · `soc_bootloader_test`, `soc_random_stress_test` |
| **Corner 3** | Đọc `RXDATA` tự xóa cờ `STATUS.rx_valid` và kiểm tra độ dài stop bit chuẩn 8-N-1 (`reg_tx_bit == 4'd9`). | `soc_bootloader_test`, `soc_cov_closure_test` |
