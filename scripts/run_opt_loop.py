#!/usr/bin/env python3
# ==============================================================================
# run_opt_loop.py - Automated ASIC Synthesis & Optimization Exploration Loop
# Course  : Chuyen de VM1 - Physical Design Final Project (RTL-to-GDSII)
# Tech    : Cadence GPDK 45nm (slow_vdd1v0_basiccells.lib)
# ==============================================================================
import subprocess
import os
import re
import sys
import time

SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
PROJECT_ROOT = os.path.abspath(os.path.join(SCRIPT_DIR, ".."))
PDK_LIB = "/home/datdatarchlinux/Projects/1_Study/HOCTAP/projects/KLTN/asiclab_ref/PDK_GPDK45/lib/slow_vdd1v0_basiccells.lib"
SRAM_LIB = "/home/datdatarchlinux/Projects/1_Study/HOCTAP/projects/KLTN/asiclab_ref/PDK_GPDK45/lib/sram_2k_macro.v"
RPT_DIR = os.path.join(PROJECT_ROOT, "reports", "syn")
os.makedirs(RPT_DIR, exist_ok=True)

MODULES = [
    ("rv32i_alu", [f"{PROJECT_ROOT}/rtl/rv32i/rv32i_alu.v"], False),
    ("rv32i_regfile", [f"{PROJECT_ROOT}/rtl/rv32i/rv32i_regfile.v"], False),
    ("pe", [f"{PROJECT_ROOT}/rtl/accel/pe.v"], False),
    ("soc_timer", [f"{PROJECT_ROOT}/rtl/periph/soc_timer.v"], False),
    ("soc_uart", [f"{PROJECT_ROOT}/rtl/periph/soc_uart.v"], False),
    ("soc_gpio", [f"{PROJECT_ROOT}/rtl/periph/soc_gpio.v"], False),
    ("soc_bus", [f"{PROJECT_ROOT}/rtl/bus/soc_bus.v"], False),
    ("sram_ctrl", [SRAM_LIB, f"{PROJECT_ROOT}/rtl/mem/sram_ctrl.v"], True),
    ("accelerator_top", [f"{PROJECT_ROOT}/rtl/accel/pe.v", f"{PROJECT_ROOT}/rtl/accel/accelerator_top.v"], True),
    ("accel_wrapper", [f"{PROJECT_ROOT}/rtl/accel/pe.v", f"{PROJECT_ROOT}/rtl/accel/accelerator_top.v", f"{PROJECT_ROOT}/rtl/accel/accel_wrapper.v"], True),
    ("rv32i_core", [
        f"{PROJECT_ROOT}/rtl/rv32i/rv32i_alu.v",
        f"{PROJECT_ROOT}/rtl/rv32i/rv32i_regfile.v",
        f"{PROJECT_ROOT}/rtl/rv32i/rv32i_core.v"
    ], True),
]

def synthesize_verilog(top_module, verilog_files, flatten=False):
    flatten_opt = "-flatten" if flatten else ""
    yosys_script = ""
    for vf in verilog_files:
        yosys_script += f"read_verilog {vf}\n"
    yosys_script += f"synth -top {top_module} {flatten_opt}\n"
    yosys_script += f"dfflibmap -liberty {PDK_LIB}\n"
    yosys_script += f"abc -liberty {PDK_LIB}\n"
    yosys_script += f"stat -liberty {PDK_LIB}\n"

    cmd = ["yosys", "-p", yosys_script]
    res = subprocess.run(cmd, stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True)
    if res.returncode != 0:
        return {"error": res.stderr}

    output = res.stdout
    area_m = re.search(rf"Chip area for module '\\{top_module}':\s*([\d\.]+)", output)
    seq_area_m = re.search(r"of which used for sequential elements:\s*([\d\.]+)", output)
    cells_m = re.findall(r"Number of cells:\s*(\d+)", output)
    dff_matches = re.findall(r"DFF[A-Z0-9_]+\s+(\d+)", output)

    total_area = float(area_m.group(1)) if area_m else 0.0
    seq_area = float(seq_area_m.group(1)) if seq_area_m else 0.0
    comb_area = total_area - seq_area
    total_cells = int(cells_m[-1]) if cells_m else 0
    seq_cells = sum(int(x) for x in dff_matches)
    comb_cells = total_cells - seq_cells

    return {
        "module": top_module,
        "total_cells": total_cells,
        "seq_cells": seq_cells,
        "comb_cells": comb_cells,
        "total_area": total_area,
        "seq_area": seq_area,
        "comb_area": comb_area
    }

def run_alu_exploration():
    print("\n" + "=" * 80)
    print(" [PHASE 1] ALU ARCHITECTURAL OPTIMIZATION LOOP")
    print("=" * 80)

    # 1. Baseline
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
    with open("/tmp/opt_alu_base.v", "w") as f:
        f.write(v_baseline)
    r_base = synthesize_verilog("rv32i_alu", ["/tmp/opt_alu_base.v"])

    # 2. Shared Adder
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
    with open("/tmp/opt_alu_shared_adder.v", "w") as f:
        f.write(v_shared_adder)
    r_shared_add = synthesize_verilog("rv32i_alu", ["/tmp/opt_alu_shared_adder.v"])

    # 3. Current active ALU (Shared Adder + Unified Shifter)
    r_unified = synthesize_verilog("rv32i_alu", [f"{PROJECT_ROOT}/rtl/rv32i/rv32i_alu.v"])

    print(f"{'ALU Architecture Variant':<35} | {'Cells':<8} | {'Total Area (um²)':<18} | {'Area Savings':<12}")
    print("-" * 80)
    print(f"{'1. Baseline (Separate Operators)':<35} | {r_base['total_cells']:<8d} | {r_base['total_area']:<18.2f} | {'Baseline':<12}")
    savings_2 = (r_base['total_area'] - r_shared_add['total_area']) / r_base['total_area'] * 100
    print(f"{'2. Shared 33-bit Adder/Sub/Cmp':<35} | {r_shared_add['total_cells']:<8d} | {r_shared_add['total_area']:<18.2f} | -{savings_2:5.1f}%")
    savings_3 = (r_base['total_area'] - r_unified['total_area']) / r_base['total_area'] * 100
    print(f"{'3. Shared Adder + Unified Shifter':<35} | {r_unified['total_cells']:<8d} | {r_unified['total_area']:<18.2f} | -{savings_3:5.1f}%")
    print("-" * 80)

def main():
    print("=" * 80)
    print(" ASIC RTL SYNTHESIS OPTIMIZATION LOOP - GPDK 45nm")
    print(f" Target Library: {PDK_LIB}")
    print("=" * 80)

    run_alu_exploration()

    print("\n" + "=" * 80)
    print(" [PHASE 2] SUBMODULE PPA BENCHMARKING (FLATTENED GATE-LEVEL METRICS)")
    print("=" * 80)

    results = []
    for mod_name, files, flat in MODULES:
        print(f"[*] Synthesizing: {mod_name:18s} (flatten={flat}) ... ", end="", flush=True)
        t0 = time.time()
        info = synthesize_verilog(mod_name, files, flat)
        t1 = time.time()
        if "error" in info:
            print(f"FAILED ({t1-t0:.1f}s)")
        else:
            print(f"DONE ({t1-t0:.1f}s) -> Area: {info['total_area']:10.2f} um², Cells: {info['total_cells']:5d}")
            results.append(info)

    summary_file = os.path.join(RPT_DIR, "opt_loop_summary.rpt")
    with open(summary_file, "w") as sf:
        sf.write("================================================================================\n")
        sf.write(" ASIC SUBMODULE SYNTHESIS PPA SUMMARY (Cadence GPDK 45nm, slow_vdd1v0)\n")
        sf.write("================================================================================\n")
        header = f"{'Module':<18} | {'Total Cells':<12} | {'Seq Cells':<10} | {'Comb Cells':<10} | {'Total Area (um²)':<18} | {'Seq Area (um²)'}\n"
        sf.write(header)
        sf.write("-" * 90 + "\n")
        print("\n" + "=" * 90)
        print(header, end="")
        print("-" * 90)
        for r in results:
            line = f"{r['module']:<18} | {r['total_cells']:<12d} | {r['seq_cells']:<10d} | {r['comb_cells']:<10d} | {r['total_area']:<18.2f} | {r['seq_area']:<10.2f}\n"
            sf.write(line)
            print(line, end="")
        print("-" * 90)
        sf.write("-" * 90 + "\n")

    print(f"\n[+] Report successfully written to: {summary_file}")

if __name__ == "__main__":
    main()
