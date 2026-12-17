# IP Spec 09 — `soc_crc32` (Hardware IEEE 802.3 CRC-32 Accelerator)

- **RTL file:** `rtl/periph/soc_crc32.v`
- **Instance & Địa chỉ:** `u_crc` · Base `0x2000_0300 – 0x2000_03FF`

## (a) Nhiệm vụ khối
Tăng tốc tính mã kiểm tra vòng **CRC-32 chuẩn IEEE 802.3** (đa thức phản xạ `0xEDB8_8320`, giá trị khởi tạo `0xFFFF_FFFF`, đảo bit cuối `^ 0xFFFF_FFFF`, tương thích 100% `zlib.crc32()`). Được dùng trực tiếp bởi **UART Secure Bootloader** để xác thực toàn vẹn ảnh firmware trước khi bật `BOOT_LOCK`.

## (b) Giao diện chân / bus chính

| Cổng | Hướng | Độ rộng | Mô tả |
|---|---|---:|---|
| `i_clk`, `i_resetn` | Input | 1, 1 | Xung nhịp 100 MHz và hard reset tích cực thấp |
| `i_req`, `i_we`, `i_addr[4:0]`, `i_wdata[31:0]` | Input | MMIO | Yêu cầu đọc/ghi 32-bit (`i_addr[4:2]`) |
| `o_rdata[31:0]`, `o_ready` | Output | 32, 1 | `o_ready = 1` trong 1 chu kỳ cho mọi truy cập trừ ghi `DATA_WORD` (stall 3 chu kỳ, xong ở chu kỳ thứ 4) |

## (c) Bảng thanh ghi MMIO (`0x2000_0300`)

| Offset | Tên | Quyền | Bit-field & Hành vi |
|---|---|---|---|
| `0x00` | `CTRL` | W | `[0]` `INIT` (W1P: đặt `reg_crc <= 32'hFFFF_FFFF`) |
| `0x04` | `DATA_BYTE` | W | `[7:0]` nạp 1 byte vào khối CRC tổ hợp 8-bit (`f_crc32_byte`), xong trong **1 chu kỳ** |
| `0x08` | `DATA_WORD` | W | `[31:0]` nạp tuần tự 4 byte little-endian (`[7:0]` → `[15:8]` → `[23:16]` → `[31:24]`), xong ở **chu kỳ thứ 4** |
| `0x0C` | `RESULT` | R | `reg_crc ^ 32'hFFFF_FFFF` (giá trị CRC-32 chuẩn cuối cùng) |
| `0x10` | `RAW` | R | Giá trị `reg_crc` nội bộ chưa đảo bit |

## (d) Cơ chế hoạt động / FSM (4 trạng thái)
- Tái sử dụng duy nhất 1 đơn vị tổ hợp `f_crc32_byte` (8 bước dịch-XOR/byte) để tiết kiệm diện tích ASIC:
  - Ghi `DATA_BYTE` tại `LP_ST_IDLE`: tính 1 byte, `o_ready = 1` ngay chu kỳ đó.
  - Ghi `DATA_WORD` tại `LP_ST_IDLE`: `o_ready = 0`, tuần tự qua `LP_ST_IDLE` (`[7:0]`) → `LP_ST_B1` (`[15:8]`) → `LP_ST_B2` (`[23:16]`) → `LP_ST_B3` (`[31:24]`, bật `o_ready = 1`) → `LP_ST_IDLE`.
- Yêu cầu giao thức: master phải giữ ổn định `i_wdata` trong suốt 4 chu kỳ ghi `DATA_WORD` (được đảm bảo bởi `soc_bus` và `ast_dmem*_handshake_stability`).

## (e) Checklist kiểm chứng gọn (Happy Case + Corner Cases)

| Loại | Kịch bản kiểm chứng | Covergroup / SVA / Test thật |
|---|---|---|
| **Happy Case** | Nạp vector chuẩn IEEE 802.3 `"123456789"` qua `DATA_BYTE` và xác nhận `RESULT == 0xCBF4_3926`, đối chiếu golden model trong `soc_scoreboard`. | `soc_full_selfcheck_test` (`[SB_CRC32]`) |
| **Corner 1** | Nạp đa word qua `DATA_WORD` (kiểm tra thứ tự little-endian & FSM 4 chu kỳ `IDLE -> B1 -> B2 -> B3`) và kiểm tra tính nhất quán `RESULT == ~RAW`. | `soc_bootloader_test`, `soc_full_selfcheck_test`, `soc_cov_closure_test` |
| **Corner 2** | Đảo 1 bit hoặc nhiều bit trong ảnh firmware truyền qua Bootloader → `CRC32.RESULT != expected_crc` → Bootloader phát `NAK 0x15` và từ chối chạy App. | `cg_uart_boot` (`corrupt_1bit`, `corrupt_multi`), `soc_bootloader_test`, `soc_random_stress_test` |
