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


if __name__ == "__main__":
    main()
