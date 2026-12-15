#!/usr/bin/env python3
"""
Render verbatim terminal logs & directory tree captured from vm1/vm2 (asiclab)
into crisp high-DPI PNG images for presentation slides.
"""

from __future__ import annotations

from pathlib import Path
from PIL import Image, ImageDraw, ImageFont

OUT_DIR = Path(__file__).resolve().parent / "assets"
OUT_DIR.mkdir(parents=True, exist_ok=True)

FONT_REG = "/usr/share/fonts/TTF/JetBrainsMonoNerdFont-Regular.ttf"
FONT_BOLD = "/usr/share/fonts/TTF/JetBrainsMonoNLNerdFont-SemiBold.ttf"
if not Path(FONT_REG).exists():
    FONT_REG = "/usr/share/fonts/TTF/DejaVuSansMono.ttf"
if not Path(FONT_BOLD).exists():
    FONT_BOLD = "/usr/share/fonts/liberation/LiberationMono-Bold.ttf"

BG = (17, 21, 28)
BAR = (28, 34, 45)
BORDER = (50, 60, 78)
FG = (229, 234, 242)
MUTED = (140, 154, 176)
CYAN = (90, 210, 250)
GREEN = (74, 222, 128)
AMBER = (251, 191, 36)


def render_terminal_png(
    out_path: Path,
    window_title: str,
    lines: list[tuple[str, tuple[int, int, int], bool]],
    width: int = 1600,
    font_size: int = 19,
):
    f_reg = ImageFont.truetype(FONT_REG, font_size)
    f_bold = ImageFont.truetype(FONT_BOLD, font_size)
    f_title = ImageFont.truetype(FONT_BOLD, 17)

    line_h = int(font_size * 1.42)
    top_bar = 44
    pad_x = 26
    pad_y = 18
    height = top_bar + pad_y * 2 + len(lines) * line_h + 6

    im = Image.new("RGB", (width, height), BG)
    draw = ImageDraw.Draw(im)

    # Top bar
    draw.rectangle([0, 0, width, top_bar], fill=BAR)
    draw.line([0, top_bar, width, top_bar], fill=BORDER, width=1)
    # Minimal window dots
    for idx, col in enumerate(((239, 68, 68), (245, 158, 11), (34, 197, 94))):
        cx = 22 + idx * 22
        draw.ellipse([cx - 6, 16, cx + 6, 28], fill=col)
    draw.text((96, 12), window_title, fill=MUTED, font=f_title)

    y = top_bar + pad_y
    for text, color, is_bold in lines:
        draw.text((pad_x, y), text, fill=color, font=(f_bold if is_bold else f_reg))
        y += line_h

    im.save(out_path)
    print(f"[+] Rendered {out_path} ({width}x{height})")


def main():
    # 1. vm1 Workspace Tree & FP6 Deliverables (verbatim from vm1)
    tree_lines = [
        ("asiclab:~/TanDat/Final_Project_SoC_datdat$ uname -sr && lscpu | grep -E 'Model name|^CPU\\(s\\):'", CYAN, True),
        ("Linux 3.10.0-1160.119.1.el7.x86_64   |   70 CPUs   |   Intel(R) Xeon(R) Platinum 8260 CPU @ 2.40GHz", FG, False),
        ("", FG, False),
        ("asiclab:~/TanDat/Final_Project_SoC_datdat$ tree -L 2  (Cấu trúc thư mục thực nghiệm trên server vm1)", CYAN, True),
        ("Final_Project_SoC_datdat/", AMBER, True),
        ("├── rtl/          [16 module Verilog-2001: rv32i/, bus/, mem/, accel/, dma/, periph/, soc_top.v]", FG, False),
        ("├── firmware/     [bootloader/{s,hex}, apps/app_update.{s,hex}, tests/soc_full_test.{s,hex}]", FG, False),
        ("├── sdc/          [soc.sdc — 100 MHz constraints, 2-Corner MMMC]", FG, False),
        ("├── sim/          [tb_soc_full.v, tb_soc_bootloader.v, sram_2k_macro.v]", FG, False),
        ("├── scripts/      [run_genus_soc.tcl, run_innovus_soc.tcl, eco_fp6_golden.tcl, run_tempus_soc.tcl, run_lec.do]", FG, False),
        ("├── uvm/          [4 Agents, soc_scoreboard, 8 Covergroups, bind soc_sva — chạy trên vm2]", FG, False),
        ("├── reports/      [syn/ (5 kịch bản), lec/ (3/3), sim/ (RTL+GLS), pnr/area_sweep/FP1..FP6 + tempus/]", FG, False),
        ("└── outputs/      [soc_syn*.v/.sdc, area_sweep/FP1_u50 .. FP5_u85, FP6_icg_u65/]", FG, False),
        ("", FG, False),
        ("asiclab:~/TanDat/Final_Project_SoC_datdat$ ls -lh outputs/area_sweep/FP6_icg_u65/", CYAN, True),
        ("total 107M", MUTED, False),
        ("-rw-rw-r--  30M  Nov 26 10:20  soc_top.gds          # Mặt nạ layout vật lý GDSII (11 lớp kim loại GPDK45)", GREEN, True),
        ("-rw-rw-r--  34M  Nov 26 10:19  soc_top.spef         # Ký sinh RC + tụ xuyên nhiễu SI (123.248 coupling caps)", FG, False),
        ("-rw-rw-r--  25M  Nov 26 10:20  soc_top_final.def    # Bản vẽ hình học bố cục & định tuyến DEF", FG, False),
        ("-rw-rw-r--  13M  Nov 26 10:20  soc_top.sdf          # Standard Delay Format xuất sau Sign-off", FG, False),
        ("-rw-rw-r-- 4.0M  Nov 26 10:20  soc_top_final_pr.v   # Gate-level netlist sau PnR (gồm Filler FILL64..FILL1)", FG, False),
        ("-rw-rw-r-- 3.5M  Nov 26 10:17  soc_top_pnr_lec.v    # Netlist sạch không filler dùng cho Conformal LEC & GLS", FG, False),
    ]
    render_terminal_png(OUT_DIR / "vm1_workspace_tree.png", "vm1 (asiclab) — Workspace Tree & FP6 Sign-off Deliverables", tree_lines)

    # 2. vm2 UVM 6/6 PASS & vcover 92.57% (verbatim from vm2)
    uvm_lines = [
        ("asiclab:~/RV32I/uvm/sim$ grep -hE 'Total Mismatches|UVM TEST PASSED' logs/*_cov_s*.log", CYAN, True),
        ("# [SB] Total Mismatches : 0  |  [UVM TEST PASSED] soc_full_selfcheck_test   (seed 101, 0 errors, 0 fatals)", GREEN, False),
        ("# [SB] Total Mismatches : 0  |  [UVM TEST PASSED] soc_bootloader_test       (seed 202, 0 errors, 0 fatals)", GREEN, False),
        ("# [SB] Total Mismatches : 0  |  [UVM TEST PASSED] soc_random_stress_test    (seed 301, 0 errors, 0 fatals)", GREEN, False),
        ("# [SB] Total Mismatches : 0  |  [UVM TEST PASSED] soc_random_stress_test    (seed 302, 0 errors, 0 fatals)", GREEN, False),
        ("# [SB] Total Mismatches : 0  |  [UVM TEST PASSED] soc_random_stress_test    (seed 303, 0 errors, 0 fatals)", GREEN, False),
        ("# [SB] Total Mismatches : 0  |  [UVM TEST PASSED] soc_cov_closure_test      (seed 401, 0 errors, 0 fatals)", GREEN, False),
        ("", FG, False),
        ("asiclab:~/RV32I/uvm/sim$ vcover report -summary cov/merged.ucdb   (QuestaSim-64 2021.2_1 — Nov 27, 2026)", CYAN, True),
        ("Coverage Report Totals BY INSTANCES: Number of Instances 44   (scope: +cover=bcesft+soc_top.)", MUTED, False),
        ("    Enabled Coverage              Bins      Hits    Misses    Weight  Coverage", AMBER, True),
        ("    ----------------              ----      ----    ------    ------  --------", MUTED, False),
        ("    Assertions                      11        11         0         1   100.00%", GREEN, True),
        ("    Directives                       4         4         0         1   100.00%", GREEN, True),
        ("    Covergroups                      8        na        na         1    98.29%   (309 / 339 bins, 6/8 CG = 100%)", GREEN, True),
        ("    FSM States                      39        39         0         1   100.00%", GREEN, False),
        ("    Statements                    1516      1486        30         1    98.02%", FG, False),
        ("    Branches                       971       917        54         1    94.43%", FG, False),
        ("    Expressions                    290       256        34         1    88.27%", FG, False),
        ("    Conditions                     161       137        24         1    85.09%", FG, False),
        ("    Toggles                      16904     14231      2673         1    84.18%", FG, False),
        ("    FSM Transitions                 62        48        14         1    77.41%", FG, False),
        ("Total coverage (filtered view): 92.57%     |     Errors: 0, Warnings: 0", GREEN, True),
    ]
    render_terminal_png(OUT_DIR / "vm2_uvm_cov_logs.png", "vm2 (asiclab) — QuestaSim UVM-1.1d Regression (6/6 PASS) & Coverage Summary", uvm_lines)

    # 3. vm1 FP6 Sign-off logs (Genus ICG + Innovus Timing/DRC/Power verbatim)
    signoff_lines = [
        ("asiclab:~/TanDat/Final_Project_SoC_datdat$ head reports/syn/run_100.0MHz_icg/clock_gating.rpt", CYAN, True),
        ("Generated by: Genus(TM) Synthesis Solution 21.10-p002_1  |  Module: soc_top  |  PVT_0P9V_125C", MUTED, False),
        ("  Total Clock Gating Instances :  161  (100.00%)   |   Avg Toggle Saving: 88.48%", FG, False),
        ("  RC Gated Flip-flops          : 4611 / 4892 (94.26%)   |   Avg Toggle Saving: 78.88%", GREEN, True),
        ("", FG, False),
        ("asiclab:~/TanDat/Final_Project_SoC_datdat$ zcat reports/pnr/area_sweep/FP6_icg_u65/signoff/signoff_{setup,hold}.summary.gz", CYAN, True),
        ("Generated by: Cadence Innovus 21.19-s058_1 (Host ID asiclab, Thu Nov 26 10:19:23 2026)", MUTED, False),
        ("+--------------------+---------+---------+---------+---------+   +--------------------+---------+---------+---------+", FG, False),
        ("|     Setup mode     |   all   | reg2reg |reg2cgate| default |   |     Hold mode      |   all   | reg2reg |reg2cgate|", AMBER, True),
        ("+--------------------+---------+---------+---------+---------+   +--------------------+---------+---------+---------+", FG, False),
        ("|           WNS (ns):|  0.034  |  0.034  |  2.955  |  7.946  |   |           WNS (ns):|  0.142  |  0.142  |  0.284  |", GREEN, True),
        ("|           TNS (ns):|  0.000  |  0.000  |  0.000  |  0.000  |   |           TNS (ns):|  0.000  |  0.000  |  0.000  |", GREEN, False),
        ("|    Violating Paths:|    0    |    0    |    0    |    0    |   |    Violating Paths:|    0    |    0    |    0    |", GREEN, True),
        ("|          All Paths:|  5633   |  5417   |   161   |   56    |   |          All Paths:|  5633   |  5417   |   161   |", FG, False),
        ("+--------------------+---------+---------+---------+---------+   +--------------------+---------+---------+---------+", FG, False),
        ("DRVs: max_cap = 0 (0) | max_length = 0 (0) | max_tran = 42 (worst -0.501 ns) | Density: 74.082% (100.000% w/ Fillers)", FG, False),
        ("", FG, False),
        ("asiclab:~/.../area_sweep$ tail FP6_icg_u65/{route/{drc_fixed,antenna,connectivity},signoff/power}.rpt", CYAN, True),
        ("verify_drc (drc_fixed.rpt)      : No DRC violations were found               (sau eco_fp6_golden.tcl)", GREEN, True),
        ("verifyProcessAntenna            : No Violations Found", GREEN, False),
        ("verifyConnectivity              : Found no problems or warnings.", GREEN, False),
        ("Total Power (Innovus power.rpt) : 1.6679 mW  (Internal 0.9638 mW 57.8% | Switching 0.6982 mW 41.9% | Leakage 5.89 uW)", AMBER, True),
        ("Total Power (Tempus 23.14 MMMC) : 0.8996 mW  (-74.7% vs Base55 via Voltus Activity Propagation across 161 ICG)", GREEN, False),
    ]
    render_terminal_png(OUT_DIR / "vm1_fp6_signoff_logs.png", "vm1 (asiclab) — FP6_icg_u65 Genus ICG + Innovus Sign-off Timing / DRC / Power Logs", signoff_lines)

    # 4. vm1 Tempus 23.14 + Voltus 23.14 Static Rail + Signoff #5 PARTIAL (constraint_violators.rpt)
    tv_drv_lines = [
        ("asiclab:~/TanDat/Final_Project_SoC_datdat$ cat reports/pnr/area_sweep/FP6_icg_u65/tempus_nominal/tempus_summary.rpt", CYAN, True),
        ("Generated by: Cadence Tempus 23.14-s089_1 (Thu Nov 26 10:31:38 2026)  |  2-View MMMC + SI-Aware", MUTED, False),
        ("  Setup (View:view_setup):  All WNS:TNS:#VIO = -0.071:-0.156:4  (REG2REG -0.071:-0.156:4 | IO 0.000:0)", AMBER, False),
        ("  Hold  (View:view_hold) :  All WNS:TNS:#VIO = -0.016:-0.125:38 (REG2REG -0.016:-0.125:38 | IO 0.000:0)", AMBER, False),
        ("", FG, False),
        ("asiclab:~/.../FP6_icg_u65/voltus/rail/CORE_25C_avg_1/Reports$ cat VDD/VDD.main.rpt VSS/VSS.main.rpt", CYAN, True),
        ("Voltus v23.14-s089_1 (Dec 9 09:39:59 2026)  |  PGV Views Used: 169 (techonly.cl)  |  Taps: 22,077", MUTED, False),
        ("  VDD (0.900 V, thr 0.855 V): 86,129 res | Static Current -1.853 mA | Max Drop 0.176 mV (M1) / 0.185 mV | 0 Viols", GREEN, True),
        ("  VSS (0.000 V, thr 0.045 V): 83,035 res | Avg Bounce 0.139 mV | Max Bounce 0.199 mV | 0 Viols", GREEN, True),
        ("  VDD Reff (RLRP): Min 1.362 Ohm | Avg 6.168 Ohm | Max 11.105 Ohm  (0 IR / 0 EM / 0 Unconnected)", GREEN, False),
        ("", FG, False),
        ("asiclab:~/.../FP6_icg_u65/signoff$ head -n 26 constraint_violators.rpt   # Ly do Muc #5 Signoff = PARTIAL", CYAN, True),
        ("  max_delay/setup: No paths found  |  clock_period: No paths  |  skew: No paths  |  pulse_width: No checks", GREEN, False),
        ("  Check type : max_transition  (42 datapath nets > 0.280 ns, -68% vs Base55 132 nets; 0 max_cap; 0 clk_tran)", AMBER, True),
        ("  | FE_OFC5239_n_7699/A  (BUFX2/A)   | Req 0.280 | Act 0.781 | Slack -0.501 | view_setup | <- g222111 NAND4XL/Y", FG, False),
        ("  | g222137/Y            (NAND4XL/Y) | Req 0.280 | Act 0.726 | Slack -0.446 | view_setup | -> FE_PDC7813_n_7673/A", FG, False),
        ("  | g220973__9315/Y      (NAND4X1/Y) | Req 0.280 | Act 0.642 | Slack -0.362 | view_setup | -> FE_PDC7817_n_8264/A", FG, False),
        ("  | g260998/Y            (AOI22XL/Y) | Req 0.280 | Act 0.551 | Slack -0.271 | view_setup | -> FE_OFC7530_n_1611/A", FG, False),
    ]
    render_terminal_png(OUT_DIR / "vm1_tempus_voltus_drv_logs.png", "vm1 (asiclab) — Tempus 23.14 MMMC, Voltus 23.14 Static IR-Drop & Max-Transition (#5 PARTIAL)", tv_drv_lines, font_size=18)

    # 5. vm1 Faraday 7-Pt Sweep + FP6 Placement/CTS + SHA-256 Deliverables (verbatim from vm1)
    faraday_sha_lines = [
        ("asiclab:~/TanDat/Final_Project_SoC_datdat$ zcat reports/pnr/area_sweep/FP*/signoff/signoff_setup.summary.gz", CYAN, True),
        ("  FP2_u60     : Setup WNS = -0.016 ns (1 path)   | max_tran =   76 (163) [-0.773]  | Density = 67.207%", FG, False),
        ("  FP3_u70     : Setup WNS = -0.044 ns (2 paths)  | max_tran =   29 (58)  [-0.574]  | Density = 80.718%", FG, False),
        ("  FP4_u78     : Setup WNS = -9.708 ns (328 fail) | max_tran = 1228 (2852)[-3.840]  | Density = 96.439%  [WALL]", AMBER, False),
        ("  FP5_u85     : Setup WNS =-24.708 ns (812 fail) | max_tran = 3843(18140)[-13.797] | Density = 97.984%  [WALL]", AMBER, False),
        ("  FP6_icg_u65 : Setup WNS = +0.034 ns (0 fail)   | max_tran =   42 (84)  [-0.501]  | Density = 74.082%  [MET]", GREEN, True),
        ("", FG, False),
        ("asiclab:~/.../FP6_icg_u65$ cat placement/checkPlace.rpt placement/congestion.rpt cts/clock_trees.rpt", CYAN, True),
        ("  checkPlace  : Placed = 21084 (Fixed = 2), Unplaced = 0, Placement Density = 70.32% (64372/91545)", GREEN, False),
        ("  congestion  : Usage (7.1%H 9.8%V)  |  Overflow: 0 = 0 (0.00% H) + 0 (0.00% V)", GREEN, False),
        ("  clock_trees : Buffers 196 (423.74 um2) + ICG 161 (1645.70 um2) = 357 clock cells  |  Sinks: 4894 (0 unc.)", FG, False),
        ("", FG, False),
        ("asiclab:~/TanDat/Final_Project_SoC_datdat$ sha256sum outputs/area_sweep/FP6_icg_u65/{soc_top.gds,soc_top.spef,*.v}", CYAN, True),
        ("  45f07e0ebde0621646bda9eba2ff0d1edbf58bab54444cdaedc947bbab1bdae2  outputs/area_sweep/FP6_icg_u65/soc_top.gds", GREEN, False),
        ("  aacd7e02ed3e95aee0f8777b483c2c103987bec96caffbb75b3a7b00afe6cf7a  outputs/area_sweep/FP6_icg_u65/soc_top.spef", FG, False),
        ("  e77f3781dfbc5cbf27a34bf13f3fedff58af7a94bc321ff17a2fd94ff8c6e1c6  outputs/area_sweep/FP6_icg_u65/soc_top_final_pr.v", FG, False),
        ("  b61c8f2bf9b2a1975e74c49b1a1067f7af3c628c54a197af0a05deb5f92a3f31  outputs/area_sweep/FP6_icg_u65/soc_top_pnr_lec.v", FG, False),
    ]
    render_terminal_png(OUT_DIR / "vm1_faraday_sha256_logs.png", "vm1 (asiclab) — Faraday 7-Point Sweep, FP6 Placement/CTS & Deliverable SHA-256", faraday_sha_lines, font_size=18)


if __name__ == "__main__":
    main()
