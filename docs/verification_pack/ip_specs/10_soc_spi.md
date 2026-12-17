# IP Spec 10 — `soc_spi` (8-bit Full-Duplex SPI Master)

- **RTL file:** `rtl/periph/soc_spi.v`
- **Instance & Địa chỉ:** `u_spi` · Base `0x2000_0400 – 0x2000_04FF`

## (a) Nhiệm vụ khối
Cung cấp bộ điều khiển **SPI Master 8-bit song công toàn phần (full-duplex, MSB-first)** hỗ trợ đầy đủ cả **4 chế độ `(CPOL, CPHA)`** (`Mode 0..3`), bộ chia xung nhịp lập trình được `clkdiv` (`0..255`), và hai chế độ điều khiển chân chọn chip `o_spi_cs_n` (tự động `cs_auto` hoặc thủ công `cs_manual`).

## (b) Giao diện chân / bus chính

| Cổng | Hướng | Độ rộng | Mô tả |
|---|---|---:|---|
| `i_clk`, `i_resetn` | Input | 1, 1 | Xung nhịp 100 MHz và hard reset tích cực thấp |
| `i_req`, `i_we`, `i_addr[4:0]`, `i_wdata[31:0]`, `o_rdata`, `o_ready` | In / Out | MMIO | Giao diện MMIO word 32-bit (`o_ready = i_req`) |
| `o_spi_sclk`, `o_spi_mosi`, `o_spi_cs_n` | Output | 1, 1, 1 | Xung nhịp SPI (idle = `cpol`), dữ liệu phát, Chip Select tích cực thấp (reset = `1`) |
| `i_spi_miso` | Input | 1 | Dữ liệu thu từ SPI Slave |

## (c) Bảng thanh ghi MMIO (`0x2000_0400`)

| Offset | Tên | Quyền | Bit-field & Reset |
|---|---|---|---|
| `0x00` | `TXDATA` | W | `[7:0]` byte phát; khởi chạy truyền 8-bit khi `CTRL.en = 1 && !STATUS.busy` |
| `0x04` | `RXDATA` | R | `[7:0]` byte thu được; **đọc `RXDATA` tự xóa `STATUS.rx_valid`** |
| `0x08` | `STATUS` | R | `[0]` `busy`, `[1]` `rx_valid` |
| `0x0C` | `CTRL` | RW | `[0]` `en` (rst=`0`), `[1]` `cpol` (rst=`0`), `[2]` `cpha` (rst=`0`), `[3]` `cs_auto` (rst=`1`), `[4]` `cs_manual` (rst=`1`), `[15:8]` `clkdiv` (nửa chu kỳ - 1, rst=`3`). Chỉ nhận ghi khi `!busy`. |

## (d) Cơ chế hoạt động / FSM (4 trạng thái)
- `LP_ST_IDLE`: Giữ `o_spi_sclk = cpol`, `o_spi_cs_n = cs_auto ? 1 : cs_manual`. Khi ghi `TXDATA` với `en = 1`: hạ `o_spi_cs_n = 0` (nếu `cs_auto`), đặt sẵn MSB lên `o_spi_mosi` (nếu `cpha = 0`), chuyển `LP_ST_LEAD`.
- `LP_ST_LEAD`: Đếm đủ `clkdiv + 1` chu kỳ, đảo `o_spi_sclk <= ~cpol` (sườn dẫn). Nếu `cpha = 0`: lấy mẫu `i_spi_miso`; nếu `cpha = 1`: xuất bit `reg_tx_shift[7]` ra `o_spi_mosi`. Chuyển `LP_ST_TRAIL`.
- `LP_ST_TRAIL`: Đếm đủ `clkdiv + 1` chu kỳ, trả `o_spi_sclk <= cpol` (sườn sau). Nếu `cpha = 1`: lấy mẫu `i_spi_miso`; nếu `cpha = 0`: dịch bit kế tiếp lên `o_spi_mosi`. Lặp 8 bit (`reg_bit_cnt`: `7 -> 0`), xong bit cuối dựng `reg_rx_valid = 1` và sang `LP_ST_DONE`.
- `LP_ST_DONE`: Giữ thêm nửa chu kỳ `clkdiv + 1`, nhả `o_spi_cs_n <= 1` (nếu `cs_auto`) rồi về `LP_ST_IDLE`.

## (e) Checklist kiểm chứng gọn (Happy Case + Corner Cases)

| Loại | Kịch bản kiểm chứng | Covergroup / SVA / Test thật |
|---|---|---|
| **Happy Case** | Truyền/nhận full-duplex ở cả 4 mode `(CPOL, CPHA) = 00, 01, 10, 11` với `spi_agent` responder và đối chiếu từng byte trong `soc_scoreboard`. | `cg_spi_master` (`cp_mode` 4/4) · `soc_full_selfcheck_test` |
| **Corner 1** | Phủ đủ **40/40** tổ hợp `mode (4) × {manual_cs, auto_cs} (2) × data_pattern (0x00, 0xFF, 0xA5, 0x5A, other)` với `cs_manual` giữ/nhả chủ động nhiều frame. | `cg_spi_master` (`cx_spi` 40/40 = `100%`) · `soc_cov_closure_test` |
| **Corner 2** | Kiểm tra tốc độ biên `clkdiv = 0` (tối đa `f_clk/2`), `1`, `2..3`, `>=4` và đảm bảo ghi `CTRL` khi `busy = 1` bị bỏ qua không làm hỏng khung đang truyền. | `cg_spi_master` (`cp_clkdiv` 4/4 = `100%`, tổng CG `55/55` bins = `100%`) · `soc_cov_closure_test` |
