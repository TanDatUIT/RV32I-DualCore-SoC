# IP Spec 07 — `soc_timer` (32-bit Down-Counter Timer)

- **RTL file:** `rtl/periph/soc_timer.v`
- **Instance & Địa chỉ:** `u_timer` · Base `0x2000_0000 – 0x2000_00FF`

## (a) Nhiệm vụ khối
Cung cấp bộ định thời đếm lùi 32-bit hỗ trợ hai chế độ **one-shot** (tự dừng khi về `0`) và **periodic** (tự nạp lại `LOAD` khi về `0`), phục vụ tạo trễ chính xác và kiểm soát timeout cho phần mềm (ví dụ Sync Timeout của Bootloader).

## (b) Giao diện chân / bus chính

| Cổng | Hướng | Độ rộng | Mô tả |
|---|---|---:|---|
| `i_clk`, `i_resetn` | Input | 1, 1 | Xung nhịp 100 MHz và hard reset tích cực thấp |
| `i_req`, `i_we`, `i_addr[4:0]`, `i_wdata[31:0]` | Input | MMIO | Yêu cầu đọc/ghi thanh ghi 32-bit (`i_addr[3:2]`) |
| `o_rdata[31:0]`, `o_ready` | Output | 32, 1 | Dữ liệu đọc về và sẵn sàng 1 chu kỳ (`o_ready = i_req`) |

## (c) Bảng thanh ghi MMIO (`0x2000_0000`)

| Offset | Tên | Quyền | Bit-field & Reset |
|---|---|---|---|
| `0x00` | `CTRL` | RW | `[0]` `en` (rst=`0`; ghi `1` đồng thời nạp `COUNT <= LOAD`), `[1]` `periodic` (rst=`0`) |
| `0x04` | `LOAD` | RW | `[31:0]` giá trị nạp lại (rst=`0`; ghi `LOAD` cập nhật đồng thời `reg_load` và `reg_cnt`) |
| `0x08` | `COUNT` | R | `[31:0]` giá trị đếm lùi hiện tại (ghi vào `0x08` bị bỏ qua) |

## (d) Cơ chế hoạt động / Bắt tay
- Phản hồi bus hoàn tất trong 1 chu kỳ (`o_ready = i_req`).
- Khi không có lệnh ghi MMIO trong chu kỳ hiện tại và `reg_en == 1`:
  - Nếu `reg_cnt > 0`: giảm `reg_cnt <= reg_cnt - 1`.
  - Nếu `reg_cnt == 0` và `reg_periodic == 1`: tự nạp lại `reg_cnt <= reg_load` và tiếp tục chạy.
  - Nếu `reg_cnt == 0` và `reg_periodic == 0` (one-shot): tự xóa `reg_en <= 0`, dừng tại `0`.

## (e) Checklist kiểm chứng gọn (Happy Case + Corner Cases)

| Loại | Kịch bản kiểm chứng | Covergroup / SVA / Test thật |
|---|---|---|
| **Happy Case** | Chế độ **one-shot** (`periodic=0`): nạp `LOAD`, bật `en=1`, kiểm tra `COUNT` giảm dần về `0` và `CTRL.en` tự trở về `0`. | `soc_full_selfcheck_test`, `soc_cov_closure_test` (`u_timer` Statements `100%`, Branches `95.00%`) |
| **Corner 1** | Chế độ **periodic** (`periodic=1`): khi `COUNT` chạm `0`, tự nạp lại `LOAD` và tiếp tục đếm mà giữ nguyên `CTRL.en = 1`. | `soc_cov_closure_test` |
| **Corner 2** | Ghi giá trị vào thanh ghi `COUNT` (`0x08`, read-only) không làm sai lệch bộ đếm; ghi `LOAD` mới cập nhật ngay `COUNT`. | `soc_cov_closure_test` |
