# SoC Specification Overview — Dual-Core RV32I SoC (`soc_top`)

- **Top module:** `rtl/soc_top.v` · **Filelist (16 tệp RTL):** `rtl/filelist_soc.f` · **SRAM Model:** `sim/sram_2k_macro.v`
- **Công nghệ mục tiêu:** ASIC Cadence GPDK 45nm (100 MHz) · Hỗ trợ mô phỏng Vivado `xsim` (`sim/`) và UVM-1.1d / QuestaSim (`uvm/`).
- **Tài liệu chi tiết từng khối:** xem thư mục [`ip_specs/`](ip_specs/) (11 IP specs) và kế hoạch kiểm chứng [`VM1_SOC_Testplan_v1.md`](VM1_SOC_Testplan_v1.md) / [`VM1_SOC_Testplan_v1.csv`](VM1_SOC_Testplan_v1.csv).

---

## 1. Sơ đồ khối kiến trúc `soc_top`

```mermaid
flowchart TB
    CPU0["rv32i_core (CPU0 / Hart 0)<br/>5-stage RV32I · Reset PC 0x0000_0000"]
    CPU1["rv32i_core (CPU1 / Hart 1)<br/>5-stage RV32I · Boot PC = CORE1_BOOT_PC"]
    DMA["soc_dma (Master 2)<br/>32-bit Word DMA · 0x1000_0100"]

    BUS["soc_bus (Dual-Channel Harvard Interconnect)<br/>Ch.1: Shared I-SRAM RR (CPU0 / CPU1 / D-Bus)<br/>Ch.2: Data/MMIO 3-Master RR (CPU0 / CPU1 / DMA) + Boot-Lock"]

    ISRAM["I-SRAM 4 KB (sram_ctrl + sram_2k_macro)<br/>0x0000_0000 - 0x0000_0FFF<br/>Boot Region 0x000..0x1FF"]
    DSRAM["D-SRAM 4 KB (sram_ctrl + sram_2k_macro)<br/>0x0000_1000 - 0x0000_1FFF"]
    NPU["Mini-NPU (accel_wrapper)<br/>4x4 INT8 Systolic + Post-Proc<br/>0x1000_0000"]
    TMR["soc_timer (0x2000_0000)"]
    UART["soc_uart 8N1 (0x2000_0100)"]
    GPIO["soc_gpio 16-bit (0x2000_0200)"]
    CRC["soc_crc32 IEEE 802.3 (0x2000_0300)"]
    SPI["soc_spi Master 4-mode (0x2000_0400)"]
    SYS["soc_sysctrl (0x2000_0500)<br/>Boot-Lock · WDT · Perf · SMP IPC"]

    CPU0 -->|I-Bus0| BUS
    CPU1 -->|I-Bus1| BUS
    CPU0 <-->|D-Bus0| BUS
    CPU1 <-->|D-Bus1| BUS
    DMA <-->|DMA Master| BUS

    BUS <--> ISRAM
    BUS <--> DSRAM
    BUS <--> NPU
    BUS <--> DMA
    BUS <--> TMR
    BUS <--> UART
    BUS <--> GPIO
    BUS <--> CRC
    BUS <--> SPI
    BUS <--> SYS

    SYS -.->|o_wdt_rst| CPU0
    SYS -.->|o_wdt_rst| DMA
    SYS -.->|o_core1_rst / o_core1_boot_pc| CPU1
    SYS -.->|o_boot_lock / soft_rst| BUS
```

---

## 2. Giao tiếp Top-Level (`soc_top`)

Parameter: `PR_UART_CLKS_PER_BIT` (mặc định `868` cho 115200 baud @ 100 MHz; UVM dùng `16` để rút ngắn thời gian mô phỏng).

| Cổng | Hướng | Độ rộng | Vai trò |
|---|---|---:|---|
| `i_clk` | Input | 1 | Xung nhịp hệ thống (100 MHz) |
| `i_resetn` | Input | 1 | Reset bất đồng bộ, tích cực mức thấp |
| `i_uart_rxd` / `o_uart_txd` | In / Out | 1 / 1 | Giao tiếp nối tiếp UART 8-N-1 (idle = `1`) |
| `i_gpio_in` / `o_gpio_out` / `o_gpio_oe` | In / Out / Out | 16 / 16 / 16 | GPIO 16-bit (ngõ vào qua đồng bộ 2-FF) |
| `o_spi_sclk` / `o_spi_mosi` / `i_spi_miso` / `o_spi_cs_n` | Out / Out / In / Out | 1×4 | SPI Master full-duplex 4 modes |
| `o_wdt_rst` | Output | 1 | Xung 1 chu kỳ báo Watchdog vừa hết hạn và reset mềm CPU0/DMA + park CPU1 |

---

## 3. Bản đồ Địa chỉ Toàn Hệ thống (Memory Map)

| Dải địa chỉ Byte | Kích thước | Slave | Đặc điểm truy cập |
|---|---:|---|---|
| `0x0000_0000 – 0x0000_0FFF` | 4 KB | `u_isram_ctrl` (I-SRAM) | Hỗ trợ `lw/lh/lb/sw/sh/sb` (`i_be[3:0]`). Vùng `0x000..0x1FF` (512 B đầu) bị khóa ghi một chiều khi `BOOT_LOCK = 1`. |
| `0x0000_1000 – 0x0000_1FFF` | 4 KB | `u_dsram_ctrl` (D-SRAM) | Hỗ trợ `i_be[3:0]` (RMW 4 chu kỳ cho byte/halfword). Truy cập song song với I-Fetch trên I-SRAM. |
| `0x1000_0000 – 0x1000_00FF` | 256 B | `u_accel` (Mini-NPU) | Word 32-bit; `A_PACK`/`B_PACK` hỗ trợ nạp nhanh qua DMA. |
| `0x1000_0100 – 0x1000_01FF` | 256 B | `u_dma` (DMA Config) | Word 32-bit; `soc_bus` chặn DMA tự truy cập `0x1000_01xx` (`w_dma_self_hit`). |
| `0x2000_0000 – 0x2000_00FF` | 256 B | `u_timer` | Word 32-bit; bộ đếm lùi one-shot / periodic. |
| `0x2000_0100 – 0x2000_01FF` | 256 B | `u_uart` | Word 32-bit; 8-N-1 TX/RX. |
| `0x2000_0200 – 0x2000_02FF` | 256 B | `u_gpio` | Word 32-bit; 16-bit vào/ra/OE. |
| `0x2000_0300 – 0x2000_03FF` | 256 B | `u_crc` | Word 32-bit; `DATA_BYTE` (1 chu kỳ), `DATA_WORD` (4 chu kỳ). |
| `0x2000_0400 – 0x2000_04FF` | 256 B | `u_spi` | Word 32-bit; SPI Master 4 modes `(CPOL, CPHA)`. |
| `0x2000_0500 – 0x2000_05FF` | 256 B | `u_sysctrl` | Word 32-bit + sideband `i_master_id[1:0]`; quản lý Boot-Lock, WDT, Perf, SMP IPC. |

---

## 4. Kiến trúc Dual-Core + DMA + Mini-NPU + Dual-SRAM

1. **Dual-Core AMP/SMP (`u_cpu0`, `u_cpu1`):**
   - Sau hard reset `i_resetn = 0`, chỉ **CPU0** chạy từ `0x0000_0000`. **CPU1** bị giữ ở trạng thái soft-reset (`o_core1_rst = 1`) vì `reg_core1_en = 0`.
   - CPU0 ghi địa chỉ entry vào `CORE1_BOOT_PC` (`0x2000_052C`) rồi bật `CORE1_CTRL[0] = 1` (`0x2000_0528`) để thả CPU1 chạy song song.
   - Hai nhân đồng bộ qua `HART_ID`, `SPINLOCK` (read test-and-set nguyên tử), và 2 hộp thư `MBOX_0TO1` / `MBOX_1TO0` (core đích đọc tự xóa cờ valid).
2. **Dual-SRAM Harvard (`u_isram_ctrl`, `u_dsram_ctrl`):**
   - Tách I-SRAM (4 KB) và D-SRAM (4 KB) dùng 2 macro `sram_2k_macro` (1024×32-bit 1RW). Khi CPU0/CPU1 fetch lệnh ở I-SRAM, giao dịch đọc/ghi D-SRAM hoặc MMIO qua Channel 2 chạy song song không xung đột.
3. **DMA + Mini-NPU Offload:**
   - CPU ghi ma trận $A, B$ vào D-SRAM, lập trình `soc_dma` với `src_inc=1, dst_inc=0, LEN_WORDS=4` để đẩy 4 word (16 phần tử INT8) trực tiếp vào `A_PACK` (`0x1000_0028`) và `B_PACK` (`0x1000_002C`), sau đó kích `accel_wrapper.CTRL.start` để tính $C = A \times B$ và hậu xử lý `ReLU -> >>> shift -> Clamp8`.

---

## 5. Luồng Bootloader & Luồng xử lý chính

### 5.1 Luồng UART Secure Bootloader (`firmware/bootloader/bootloader.s`)
1. CPU0 khởi chạy tại `0x0000_0000`, chờ byte đồng bộ `0x7F` trên UART RX (có cơ chế **Sync Timeout**: nếu hết thời gian chờ mà không nhận được `0x7F`, Bootloader tự nhảy thẳng tới App đã nạp sẵn tại `0x0000_0200`).
2. Khi nhận đúng `0x7F`: Bootloader reset HW `CRC32`, trả `'y'` (`0x79`), nhận byte độ dài `N` (`1..255` word).
3. Nhận lần lượt `N` word (4 byte/word, little-endian), ghi vào vùng App I-SRAM `0x0000_0200 + 4*k`, đẩy song song vào `CRC32.DATA_WORD` và trả `ACK` (`0x06`) sau mỗi word.
4. Nhận 4 byte `expected_crc` và so với `CRC32.RESULT`:
   - **Sai CRC:** trả `NAK` (`0x15`), giữ `BOOT_LOCK = 0`, quay lại chờ nạp mới.
   - **Đúng CRC:** trả `EOT` (`0x04`), ghi `BOOT_LOCK = 1` (khóa cứng 512 B đầu `0x000..0x1FF` tới khi hard reset), rồi nhảy vào `0x0000_0200`.

### 5.2 Chu kỳ bảo vệ Watchdog (`soc_sysctrl` + `soc_bus`)
- Khi `WDT_CTRL.en = 1` và `WDT_CNT` đếm về `0` mà không được kick bằng khóa `0x5A5A_A5A5`:
  - `soc_sysctrl` phát xung `o_wdt_rst = 1` đúng **1 chu kỳ**, dựng cờ `WDT_CTRL.expired = 1` (W1C), tự tắt `WDT_CTRL.en`, tự **park CPU1** (`core1_en <= 0`) và giải phóng spinlock/mailbox.
  - `soc_dma` hủy burst hiện tại; `soc_bus` chặn xung `ready` mồ côi trả về master đang reset trong khi vẫn để slave nhiều chu kỳ hoàn tất sạch.

---

## 6. Ghi chú nhanh phục vụ trả lời phản biện

| Câu hỏi thường gặp | Câu trả lời bám RTL & bằng chứng thật |
|---|---|
| **Tại sao `sram_ctrl` mất 4 chu kỳ cho `sb`/`sh` nhưng chỉ 2 chu kỳ cho `sw`/đọc?** | Hard macro `sram_2k_macro` là 1RW 32-bit không có chân byte-enable; do đó ghi lẻ byte/halfword bắt buộc phải thực hiện Read-Modify-Write (`IDLE -> RMW_MRG -> RMW_WR -> WR_RSP`). |
| **Tại sao `cg_rv32i_hazards` dừng ở `89.44%` (còn 26/83 bin chưa hit)?** | Do độ trễ I-Fetch 2 chu kỳ từ `sram_ctrl`, tín hiệu `reg_ifid_valid` và `reg_idex_valid` không bao giờ cùng bằng `1` trên cùng chu kỳ. Vì vậy `load_use_stall` (7 bin) và `jal_after_mem` (3 bin) là *structurally unreachable* trên RTL hiện tại; phần còn lại là tổ hợp cross bị che ưu tiên (`br_taken` ưu tiên hơn `fwd_memwb`). |
| **Cơ chế chống khóa chết bus khi WDT reset giữa lúc slave đang bận là gì?** | `soc_bus` chốt cờ `reg_isram_drop` / `reg_d_drop` khi thấy soft-reset của master đang giữ giao dịch: chặn `o_*_ready` mồ côi gửi về master nhưng vẫn đợi slave trả `ready` rồi mới về `IDLE` (được chứng minh bằng `ast_soft_rst_suppress_orphan_ready` đạt 0 fail). |
| **Tình trạng kiểm chứng hiện tại ra sao?** | 6/6 UVM regression PASS (`0` `UVM_ERROR`, `0` `UVM_FATAL`, `0` mismatches), Total Coverage **`92.57%`**, Functional Covergroups **`98.29%`** (`6/8` CG đạt `100%`), SVA **`11/11` (100%)**, Cover Directives **`4/4` (100%)**, FSM States **`39/39` (100%)**. |
