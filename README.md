# Final Project SoC — RTL → GDSII trên Cadence GPDK 45 nm

Đồ án cuối khóa **VM1 — Physical Design** (không phải KLTN).
Toàn bộ RTL + kịch bản Genus/Innovus/Tempus được đóng gói trong thư mục này và
chạy trên máy chủ `vm1` (`192.168.26.26`, user `s23520574`, PDK `~/PDK_GPDK45`).

> Thư mục `../Final_Project_SoC/` là bản làm trước đó — **không bị sửa** bởi
> project này. Đây là repo git riêng, nhánh `agent/soc-pd-flow`.

---

## 1. Kiến trúc SoC (`rtl/soc_top.v`)

| Thành phần | File | Ghi chú |
|---|---|---|
| Master CPU — RV32I 5 tầng | `rtl/rv32i/rv32i_core.v` (+ `rv32i_alu.v`, `rv32i_regfile.v`) | IF/ID/EX/MEM/WB, forwarding đầy đủ, load-use interlock, branch/jump flush, 2 cổng bus (I-fetch + load/store) |
| Interconnect | `rtl/bus/soc_bus.v` | Giải mã địa chỉ, arbiter 2 master (load/store ưu tiên hơn I-fetch), 5 slave, valid/ready |
| Memory subsystem | `rtl/mem/sram_ctrl.v` | Bọc hard macro `sram_2k_macro` (1024×32, 1RW, `CEN/WEN` active-low, **không có byte-enable**) → hỗ trợ `sb/sh/sw` bằng read-modify-write 3 chu kỳ |
| Hardware accelerator | `rtl/accel/accel_wrapper.v` + `accelerator_top.v` + `pe.v` | Mảng systolic 4×4 (16 PE, MAC 8×8 → acc 20-bit), wrapper MMIO nạp ma trận A/B theo kiểu streaming |
| Timer | `rtl/periph/soc_timer.v` | Down-counter 32-bit, reload, enable/periodic |
| UART | `rtl/periph/soc_uart.v` | 8N1, `PR_CLKS_PER_BIT = 868` @100 MHz (115200 baud), TX + RX có synchronizer 3 tầng |
| GPIO | `rtl/periph/soc_gpio.v` | 16-bit, thanh ghi DATA_IN / DATA_OUT / OE |

### Memory map (byte)

| Địa chỉ | Vùng | Slave |
|---|---|---|
| `0x0000_0000 – 0x0000_0FFF` | SRAM 4 KB (`sram_2k_macro`) | `sram_ctrl` |
| `0x1000_0000 – 0x1000_00FF` | Accelerator MMIO | `accel_wrapper` |
| `0x2000_0000 – 0x2000_001F` | Timer | `soc_timer` |
| `0x2000_0100 – 0x2000_011F` | UART | `soc_uart` |
| `0x2000_0200 – 0x2000_021F` | GPIO | `soc_gpio` |

Reset vector = `0x0000_0000` (SRAM), nên firmware nạp vào macro qua `INIT_FILE`
của model hành vi `sim/sram_2k_macro.v` khi mô phỏng.

### Thanh ghi accelerator (`0x1000_0000`)

| Offset | Tên | Mô tả |
|---|---|---|
| `0x00` | CTRL | `[0]` start (tự xoá), `[1]` clear (tự xoá) |
| `0x04` | STATUS | `[0]` busy, `[1]` done (sticky, xoá khi đọc) |
| `0x08` | A_IDX | chỉ số phần tử A `0..15` (`A[i][k] → i*4+k`) |
| `0x0C` | A_DATA | giá trị 8-bit signed |
| `0x10` | B_IDX | chỉ số phần tử B `0..15` (`B[k][j] → k*4+j`) |
| `0x14` | B_DATA | giá trị 8-bit signed |
| `0x18` | R_IDX | `[1:0]` hàng kết quả, `[3:2]` cột kết quả |
| `0x1C` | R_DATA | accumulator 20-bit signed |

---

## 2. Cấu trúc thư mục

```
Final_Project_SoC_datdat/
├── rtl/
│   ├── filelist_soc.f          # danh sách RTL cho Genus (KHÔNG gồm model SRAM)
│   ├── soc_top.v
│   ├── rv32i/                  # alu, regfile, core
│   ├── bus/soc_bus.v
│   ├── mem/sram_ctrl.v
│   ├── accel/                  # pe, accelerator_top, accel_wrapper
│   └── periph/                 # timer, uart, gpio
├── sim/sram_2k_macro.v         # model hành vi của macro (chỉ dùng cho sim/lint)
├── sdc/soc.sdc                 # clock + I/O + derate/uncertainty
├── scripts/
│   ├── run_genus_soc.tcl       # tổng hợp → outputs/soc_syn.v + soc_syn.sdc
│   ├── run_innovus_soc.tcl     # floorplan → PDN → place → CTS → route → SPEF/GDS
│   ├── run_voltus_irdrop.tcl   # IR-drop (rail engine trong Innovus)
│   ├── run_tempus_soc.tcl      # STA sign-off netlist + SPEF
│   ├── soc.view                # MMMC: 2 lib (stdcell + SRAM), RC corner 125 °C
│   ├── push_to_server.sh       # tar-over-ssh → vm1
│   ├── run_remote.sh           # chạy syn/pnr/voltus/tempus/status trên vm1
│   └── pull_results.sh         # lấy outputs/reports về local
├── work_syn/ work_pnr/         # thư mục làm việc trên server (gitignore)
├── outputs/ reports/           # kết quả (gitignore)
└── README.md
```

---

## 3. Kiểm tra RTL ở local (lint, không mô phỏng)

```bash
cd ~/Projects/1_Study/ChuyenDe_VM1/Final_Project_SoC_datdat
env -u VERILATOR_ROOT verilator --lint-only -Wall --sv --no-timing \
    -Wno-TIMESCALEMOD -Wno-ASSIGNDLY -Wno-UNUSEDSIGNAL -Wno-UNUSEDPARAM \
    -Irtl -f rtl/filelist_soc.f sim/sram_2k_macro.v --top-module soc_top
```

`env -u VERILATOR_ROOT` là bắt buộc trên máy này (biến môi trường trỏ sai
đường dẫn làm mọi lệnh `verilator` fail). Không chạy mô phỏng ở local vì Questa
Starter thiếu license `svverification`.

---

## 4. Chạy trên vm1

```bash
cd ~/Projects/1_Study/ChuyenDe_VM1/Final_Project_SoC_datdat

# 0) đồng bộ sang server (chỉ trong LAN trường)
./scripts/push_to_server.sh

# 1) tổng hợp
./scripts/run_remote.sh syn

# 2) Physical Design (floorplan → GDSII)
./scripts/run_remote.sh pnr

# 3) sign-off (tuỳ chọn, chạy sau pnr)
./scripts/run_remote.sh voltus
./scripts/run_remote.sh tempus

# 4) xem log / trạng thái
./scripts/run_remote.sh status

# 5) lấy kết quả về local
./scripts/pull_results.sh
```

Chạy nền với `BG=1 ./scripts/run_remote.sh pnr` (Innovus có thể mất vài chục
phút). Nếu `push` báo `TIMEOUT`: đang ngoài LAN trường — **không retry**, chạy lại
khi vào mạng trường.

Lệnh tương đương nếu đứng trực tiếp trên server:

```bash
export PDK=$HOME/PDK_GPDK45
genus   -no_gui -files scripts/run_genus_soc.tcl   -log work_syn/genus.log   < /dev/null
innovus -no_gui -files scripts/run_innovus_soc.tcl -log work_pnr/innovus.log < /dev/null
innovus -no_gui -files scripts/run_voltus_irdrop.tcl -log reports/pnr/voltus.log < /dev/null
tempus  -no_gui -files scripts/run_tempus_soc.tcl  -log reports/pnr/tempus.log < /dev/null
```

---

## 5. Ràng buộc thời gian (`sdc/soc.sdc`)

| Hạng mục | Giá trị |
|---|---|
| Clock | `clk`, chu kỳ **10.0 ns (100 MHz)**, waveform `{0, 5.0}` |
| Đổi tần số | `export SOC_CLK_PERIOD=5.0` → 200 MHz (hoặc `6.667` → 150 MHz) |
| Uncertainty | setup `1.5 %` chu kỳ, hold `0.5 %` chu kỳ |
| Transition | 0.08 ns; latency source 0.5 ns + on-chip 0.3 ns |
| I/O delay | UART và GPIO: input/output `1.0 ns` max, `0.2 ns` min |
| Reset | `i_resetn` false-path (bất đồng bộ, được resync trong thiết kế) |
| Drive / load | `INVX2` cho input, `0.05 pF` cho output |
| Design rule | `max_transition 0.28`, `max_capacitance 0.25`, `max_fanout 32` |

---

## 6. Nội dung flow Physical Design (`scripts/run_innovus_soc.tcl`)

1. `init_design` với MMMC `soc.view` (2 lib: `slow_vdd1v0_basiccells.lib` +
   `sram_2k_macro.lib`), LEF tech + cell + macro, `VDD/VSS`.
2. **Floorplan**: `floorPlan -site CoreSite -r 1.0 0.55 15 15 15 15`
   (util 55 %, die tự tính từ diện tích netlist thực), đặt macro SRAM ở góc
   trên-trái core, orientation `R0` (chân tín hiệu nằm ở cạnh dưới macro nên
   hướng vào core), `addHaloToBlock 5 5 5 5` + hard placement blockage,
   `editPin` cho clock/reset/UART/GPIO.
3. **PDN**: core ring `Metal11` (trên/dưới) + `Metal10` (trái/phải), width 3.0;
   block ring quanh macro `Metal5/Metal6`; stripe `Metal8` (dọc) + `Metal9`
   (ngang) cách 25 µm; `sroute` followpin + blockPin.
4. **Placement**: `place_opt_design`, `checkPlace`, `reportCongestion`.
5. **CTS (CCOpt)**: `target_skew = 80 ps`, `create_ccopt_clock_tree_spec`,
   `ccopt_design`, `optDesign -postCTS` rồi `-postCTS -hold`.
6. **NanoRoute**: timing-driven + SI-driven, `routeSiEffort high`, antenna fix,
   `routeDesign`, `optDesign -postRoute` (+ hold), `addFiller FILL1..FILL64`,
   `ecoRoute -fix_drc`, `verifyGeometry/Connectivity/Antenna`.
7. **Sign-off**: `extractRC` + `rcOut -spef outputs/soc_top.spef`,
   `timeDesign -postRoute` (setup/hold), `summaryReport`, `report_power`,
   rail analysis (Voltus engine), `saveNetlist`, `defOut`, `streamOut` GDSII.

Checkpoint trong `work_pnr/DBS/`: `floorplan.enc → powerplan.enc →
placement.enc → cts.enc → routed.enc → signoff.enc`.

---

## 7. Kết quả kỳ vọng (outputs/)

| File | Nội dung |
|---|---|
| `soc_syn.v` / `soc_syn.sdc` | netlist + SDC sau tổng hợp |
| `soc_top_final_pr.v` | netlist sau PnR (kèm filler) |
| `soc_top.spef` | ký sinh RC trích xuất |
| `soc_top.def`, `soc_top.gds` | layout |
| `reports/syn/*.rpt` | area / timing / power / qor |
| `reports/pnr/{floorplan,placement,cts,route,signoff}/*` | congestion, clock tree, timing, DRC, IR |

Số liệu PPA (area, WNS/TNS, power, số gate) chỉ được ghi vào báo cáo **sau khi
đọc report thật trên server** — không suy đoán.

---

## 8. Giới hạn đã biết của kit GPDK45 trên vm1

| Vấn đề | Ảnh hưởng | Cách xử lý trong flow |
|---|---|---|
| PDK **không có GDS** của stdcell/macro (chỉ LEF/LIB) | `streamOut` chạy nhưng GDS không đầy đủ để LVS/DRC sign-off | ghi rõ trong báo cáo; GDS chỉ mang tính minh hoạ |
| `qrc/gpdk045.tch` không decrypt được với Innovus 21.19 | không dùng được QRC tech | `setExtractRCMode -engine postRoute -effortLevel low` (extract bằng tech file), đúng như lab SIGN OFF |
| Không có cell ICG trong lib | không chèn clock gating | không bật `lp_insert_clock_gating`; RTL dùng enable tại FF |
| Không có well-tap/endcap cell | bỏ qua bước tap/endcap | không gọi `addWellTap/addEndCap` |
| Không có `.cl` current library | Voltus/rail analysis không có dòng điện | `catch` lại, ghi IR-drop = **N/A**, không tuyên bố pass |
| License 1 CPU | chạy chậm | `max_cpus 1` (Genus), `setMultiCpuUsage -localCpu 1` (Innovus) |
| `scp` hỏng do banner `.bashrc` | không copy file được | `push/pull` dùng tar qua stdin/stdout của ssh, có cắt banner |

---

## 9. Đối chiếu yêu cầu đồ án

| Yêu cầu (`[[PD Final Project]]`) | Thực hiện |
|---|---|
| Master CPU RV32I 5 tầng | `rtl/rv32i/rv32i_core.v` |
| Memory subsystem dùng hard macro `sram_2k_macro` (LEF/LIB GPDK45) | `rtl/mem/sram_ctrl.v` + macro trong `init_lef_file`/`soc.view` |
| Hardware accelerator + bus wrapper handshake | `rtl/accel/accel_wrapper.v` (MMIO valid/ready) |
| 3 ngoại vi Timer/UART/GPIO qua MMIO | `rtl/periph/` + decode trong `soc_bus.v` |
| `filelist_soc.f` | `rtl/filelist_soc.f` |
| SDC clock 5–10 ns + uncertainty/latency/transition + I/O delay UART/GPIO | `sdc/soc.sdc` |
| Genus: nạp 2 lib, syn_generic/map/opt, xuất netlist + SDC | `scripts/run_genus_soc.tcl` |
| Innovus: floorplan + halo/blockage, core/macro ring + followpin + stripe, placement/congestion, CCOpt skew, NanoRoute SI, setup/hold closure, SPEF, STA, IR-drop, GDSII | `scripts/run_innovus_soc.tcl`, `scripts/run_voltus_irdrop.tcl`, `scripts/run_tempus_soc.tcl` |
| Cấu trúc `rtl/ scripts/ sdc/ work_pnr/` | có sẵn (thêm `sim/`, `outputs/`, `reports/`) |
| Đồng bộ lên vm1 qua SSH | `scripts/push_to_server.sh`, `run_remote.sh`, `pull_results.sh` |

---

## 10. Ghi chú thiết kế SRAM

- Macro: 80 × 100 µm, 1024 × 32-bit, 1 cổng đọc/ghi đồng bộ, `CEN`/`WEN`
  active-low, **không có byte-enable**.
- Chân tín hiệu chỉ nằm ở **cạnh dưới** macro (Metal3, `y = 0..2 µm`) → đặt
  macro `R0` ở phía trên core để chân hướng xuống core.
- `VDD/VSS` của macro là dải Metal4 full-width (`y = 0..2`, `10..12`, `80..82`,
  `90..92`) → block ring Metal5/Metal6 + `sroute -connect blockPin` để nối.
- Ghi byte/half dùng read-modify-write trong `sram_ctrl` (3 chu kỳ macro), vì
  macro không hỗ trợ byte-enable.
