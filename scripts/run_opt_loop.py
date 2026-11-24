#!/usr/bin/env python3
# ==============================================================================
# run_opt_loop.py - Automated ASIC Synthesis & Optimization Exploration Loop
# Course  : Chuyen de VM1 - Physical Design Final Project (RTL-to-GDSII)
# Tech    : Cadence GPDK 45nm (slow_vdd1v0_basiccells.lib + sram_2k_macro.lib)
# ==============================================================================
import os
import re
import shutil
import subprocess
import time

SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
PROJECT_ROOT = os.path.abspath(os.path.join(SCRIPT_DIR, ".."))
PDK_LIB = "/home/datdatarchlinux/Projects/1_Study/HOCTAP/projects/KLTN/asiclab_ref/PDK_GPDK45/lib/slow_vdd1v0_basiccells.lib"
SRAM_LIB = "/home/datdatarchlinux/Projects/1_Study/HOCTAP/projects/KLTN/asiclab_ref/PDK_GPDK45/lib/sram_2k_macro.lib"
RPT_DIR = os.path.join(PROJECT_ROOT, "reports", "yosys_gpdk45")
os.makedirs(RPT_DIR, exist_ok=True)

YOSYS_BIN = "/home/datdatarchlinux/tools/oss-cad-suite/bin/yosys"
if not os.path.exists(YOSYS_BIN):
    YOSYS_BIN = shutil.which("yosys") or "yosys"

SRAM_BB_VERILOG = "/tmp/sram_2k_macro_bb.v"
SRAM_BB_SRC = """(* blackbox *)
module sram_2k_macro (
    input  wire        CLK,
    input  wire        CEN,
    input  wire        WEN,
    input  wire [9:0]  A,
    input  wire [31:0] D,
    output wire [31:0] Q
);
endmodule
"""


def read_filelist_rtl():
    flist_path = os.path.join(PROJECT_ROOT, "rtl", "filelist_soc.f")
    files = []
    with open(flist_path, "r", encoding="utf-8") as f:
        for line in f:
            trimmed = line.strip()
            if trimmed and not trimmed.startswith("//") and not trimmed.startswith("#"):
                files.append(os.path.join(PROJECT_ROOT, trimmed))
    return files


SOC_TOP_FILES = read_filelist_rtl() + [SRAM_BB_VERILOG]

MODULES = [
    ("rv32i_alu", [f"{PROJECT_ROOT}/rtl/rv32i/rv32i_alu.v"], False),
    ("rv32i_regfile", [f"{PROJECT_ROOT}/rtl/rv32i/rv32i_regfile.v"], False),
    ("pe", [f"{PROJECT_ROOT}/rtl/accel/pe.v"], False),
    ("soc_timer", [f"{PROJECT_ROOT}/rtl/periph/soc_timer.v"], False),
    ("soc_uart", [f"{PROJECT_ROOT}/rtl/periph/soc_uart.v"], False),
    ("soc_gpio", [f"{PROJECT_ROOT}/rtl/periph/soc_gpio.v"], False),
    ("soc_crc32", [f"{PROJECT_ROOT}/rtl/periph/soc_crc32.v"], False),
    ("soc_spi", [f"{PROJECT_ROOT}/rtl/periph/soc_spi.v"], False),
    ("soc_sysctrl", [f"{PROJECT_ROOT}/rtl/periph/soc_sysctrl.v"], False),
    ("soc_dma", [f"{PROJECT_ROOT}/rtl/dma/soc_dma.v"], False),
    ("soc_bus", [f"{PROJECT_ROOT}/rtl/bus/soc_bus.v"], False),
    ("sram_ctrl", [SRAM_BB_VERILOG, f"{PROJECT_ROOT}/rtl/mem/sram_ctrl.v"], True),
    ("accelerator_top", [f"{PROJECT_ROOT}/rtl/accel/pe.v", f"{PROJECT_ROOT}/rtl/accel/accelerator_top.v"], True),
    (
        "accel_wrapper",
        [
            f"{PROJECT_ROOT}/rtl/accel/pe.v",
            f"{PROJECT_ROOT}/rtl/accel/accelerator_top.v",
            f"{PROJECT_ROOT}/rtl/accel/accel_wrapper.v",
        ],
        True,
    ),
    (
        "rv32i_core",
        [
            f"{PROJECT_ROOT}/rtl/rv32i/rv32i_alu.v",
            f"{PROJECT_ROOT}/rtl/rv32i/rv32i_regfile.v",
            f"{PROJECT_ROOT}/rtl/rv32i/rv32i_core.v",
        ],
        True,
    ),
    ("soc_top", SOC_TOP_FILES, True),
]


def synthesize_verilog(top_module, verilog_files, flatten=False):
    flatten_opt = "-flatten" if flatten else ""
    yosys_script = ""
    for vf in verilog_files:
        yosys_script += f"read_verilog {vf}\n"
    yosys_script += f"synth -top {top_module} {flatten_opt}\n"
    yosys_script += f"dfflibmap -liberty {PDK_LIB}\n"
    yosys_script += f"abc -liberty {PDK_LIB}\n"
    yosys_script += "opt_clean -purge\n"
    yosys_script += f"stat -liberty {PDK_LIB} -liberty {SRAM_LIB}\n"

    cmd = [YOSYS_BIN, "-Q", "-p", yosys_script]
    res = subprocess.run(cmd, stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True)
    if res.returncode != 0:
        return {"error": res.stderr}

    output = res.stdout
    area_m = re.search(rf"Chip area for module '\\{top_module}':\s*([\d\.]+)", output)
    seq_area_m = re.search(r"of which used for sequential elements:\s*([\d\.]+)", output)
    cells_m = re.findall(r"Number of cells:\s*(\d+)", output)
    dff_matches = re.findall(r"\bDFF[A-Z0-9_]+\s+(\d+)", output)
    sram_matches = re.findall(r"\bsram_2k_macro\s+(\d+)", output)

    total_area = float(area_m.group(1)) if area_m else 0.0
    seq_area = float(seq_area_m.group(1)) if seq_area_m else 0.0
    total_cells = int(cells_m[-1]) if cells_m else 0
    seq_cells = sum(int(x) for x in dff_matches)
    sram_cnt = int(sram_matches[-1]) if sram_matches else 0
    comb_cells = total_cells - seq_cells - sram_cnt

    return {
        "module": top_module,
        "total_cells": total_cells,
        "seq_cells": seq_cells,
        "comb_cells": comb_cells,
        "sram_macros": sram_cnt,
        "total_area": total_area,
        "seq_area": seq_area,
        "comb_area": total_area - seq_area - (sram_cnt * 8000.0),
    }


def run_alu_exploration():
    print("\n" + "=" * 84)
    print(" [PHASE 1] ALU ARCHITECTURAL OPTIMIZATION LOOP")
    print("=" * 84)

    v_baseline = """
    module rv32i_alu (input [3:0] i_alu_op, input [31:0] i_op_a, i_op_b, output reg [31:0] o_result);
        always @(*) begin
            case (i_alu_op)
                4'd0: o_result = i_op_a + i_op_b;
                4'd1: o_result = i_op_a - i_op_b;
                4'd2: o_result = i_op_a << i_op_b[4:0];
                4'd3: o_result = {31'd0, ($signed(i_op_a) < $signed(i_op_b))};
                4'd4: o_result = {31'd0, (i_op_a < i_op_b)};
                4'd5: o_result = i_op_a ^ i_op_b;
                4'd6: o_result = i_op_a >> i_op_b[4:0];
                4'd7: o_result = $signed(i_op_a) >>> i_op_b[4:0];
                4'd8: o_result = i_op_a | i_op_b;
                4'd9: o_result = i_op_a & i_op_b;
                default: o_result = i_op_b;
            endcase
        end
    endmodule
    """
    v_shared_adder = """
    module rv32i_alu (input [3:0] i_alu_op, input [31:0] i_op_a, i_op_b, output reg [31:0] o_result);
        wire w_is_sub = (i_alu_op == 4'd1) || (i_alu_op == 4'd3) || (i_alu_op == 4'd4);
        wire [31:0] w_b_inv = w_is_sub ? ~i_op_b : i_op_b;
        wire [32:0] w_adder = {1'b0, i_op_a} + {1'b0, w_b_inv} + {32'd0, w_is_sub};
        wire w_slt = (i_op_a[31] != i_op_b[31]) ? i_op_a[31] : w_adder[31];
        wire w_sltu = ~w_adder[32];
        always @(*) begin
            case (i_alu_op)
                4'd0: o_result = w_adder[31:0];
                4'd1: o_result = w_adder[31:0];
                4'd2: o_result = i_op_a << i_op_b[4:0];
                4'd3: o_result = {31'd0, w_slt};
                4'd4: o_result = {31'd0, w_sltu};
                4'd5: o_result = i_op_a ^ i_op_b;
                4'd6: o_result = i_op_a >> i_op_b[4:0];
                4'd7: o_result = $signed(i_op_a) >>> i_op_b[4:0];
                4'd8: o_result = i_op_a | i_op_b;
                4'd9: o_result = i_op_a & i_op_b;
                default: o_result = i_op_b;
            endcase
        end
    endmodule
    """
    with open("/tmp/opt_alu_base.v", "w", encoding="utf-8") as f:
        f.write(v_baseline)
    with open("/tmp/opt_alu_shared_adder.v", "w", encoding="utf-8") as f:
        f.write(v_shared_adder)

    r_base = synthesize_verilog("rv32i_alu", ["/tmp/opt_alu_base.v"])
    r_shared_add = synthesize_verilog("rv32i_alu", ["/tmp/opt_alu_shared_adder.v"])
    r_unified = synthesize_verilog("rv32i_alu", [f"{PROJECT_ROOT}/rtl/rv32i/rv32i_alu.v"])

    lines = [
        f"{'ALU Architecture Variant':<35} | {'Cells':<8} | {'Total Area (um2)':<18} | {'Savings'}",
        "-" * 84,
        f"{'1. Baseline (Separate Operators)':<35} | {r_base['total_cells']:<8d} | {r_base['total_area']:<18.2f} | Baseline",
    ]
    s2 = (r_base["total_area"] - r_shared_add["total_area"]) / r_base["total_area"] * 100.0
    lines.append(
        f"{'2. Shared 33-bit Adder/Sub/Cmp':<35} | {r_shared_add['total_cells']:<8d} | {r_shared_add['total_area']:<18.2f} | -{s2:5.1f}%"
    )
    s3 = (r_base["total_area"] - r_unified["total_area"]) / r_base["total_area"] * 100.0
    lines.append(
        f"{'3. Shared Adder + Unified Shifter':<35} | {r_unified['total_cells']:<8d} | {r_unified['total_area']:<18.2f} | -{s3:5.1f}%"
    )
    lines.append("-" * 84)
    for ln in lines:
        print(ln)
    return "\n".join(lines)


def main():
    with open(SRAM_BB_VERILOG, "w", encoding="utf-8") as f:
        f.write(SRAM_BB_SRC)

    try:
        print("=" * 84)
        print(" ASIC RTL SYNTHESIS OPTIMIZATION LOOP - GPDK 45nm (Yosys Gate-Level)")
        print(f" Yosys Binary  : {YOSYS_BIN}")
        print(f" Target Lib    : {PDK_LIB}")
        print(f" SRAM Macro Lib: {SRAM_LIB}")
        print("=" * 84)

        alu_report = run_alu_exploration()

        print("\n" + "=" * 84)
        print(" [PHASE 2] MODULE & FULL-CHIP DUAL-CORE PPA (GPDK45 SLOW_VDD1V0)")
        print("=" * 84)

        results = []
        for mod_name, files, flat in MODULES:
            print(f"[*] Synthesizing: {mod_name:18s} (flatten={flat}) ... ", end="", flush=True)
            t0 = time.time()
            info = synthesize_verilog(mod_name, files, flat)
            t1 = time.time()
            if "error" in info:
                print(f"FAILED ({t1-t0:.1f}s)\n{info['error']}")
                raise RuntimeError(f"Yosys failed for {mod_name}")
            print(
                f"DONE ({t1-t0:.1f}s) -> Area: {info['total_area']:10.2f} um2, "
                f"Cells: {info['total_cells']:5d} (FF={info['seq_cells']}, SRAM={info['sram_macros']})"
            )
            results.append(info)

        summary_file = os.path.join(RPT_DIR, "opt_loop_summary.rpt")
        header = (
            f"{'Module':<18} | {'Cells':<7} | {'FFs':<6} | {'Comb':<7} | "
            f"{'SRAM':<4} | {'Total Area (um2)':<16} | {'Seq Area (um2)'}\n"
        )
        with open(summary_file, "w", encoding="utf-8") as sf:
            sf.write("========================================================================================\n")
            sf.write(" ASIC SYNTHESIS GPDK45 SUMMARY (Yosys + slow_vdd1v0_basiccells + sram_2k_macro)\n")
            sf.write("========================================================================================\n")
            sf.write(alu_report + "\n\n")
            sf.write(header)
            sf.write("-" * 88 + "\n")
            print("\n" + "=" * 88)
            print(header, end="")
            print("-" * 88)
            for r in results:
                line = (
                    f"{r['module']:<18} | {r['total_cells']:<7d} | {r['seq_cells']:<6d} | "
                    f"{r['comb_cells']:<7d} | {r['sram_macros']:<4d} | "
                    f"{r['total_area']:<16.2f} | {r['seq_area']:<10.2f}\n"
                )
                sf.write(line)
                print(line, end="")
            print("-" * 88)
            sf.write("-" * 88 + "\n")

        print(f"\n[+] Report written to: {summary_file}")
    finally:
        for tmp in (SRAM_BB_VERILOG, "/tmp/opt_alu_base.v", "/tmp/opt_alu_shared_adder.v"):
            if os.path.exists(tmp):
                os.remove(tmp)


if __name__ == "__main__":
    main()
