#!/usr/bin/env bash
# =============================================================================
# run_sim.sh - Chay mo phong Cadence Xcelium tren server vm1
# Usage:
#   ./scripts/run_sim.sh [full|boot|all] [rtl|syn|pnr] [vcd]
# =============================================================================
set -euo pipefail

PROJ_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$PROJ_DIR"

TEST="${1:-all}"
MODE="${2:-rtl}"
VCD_OPT="${3:-}"
PDK_DIR="${PDK:-${PDK_ROOT:-$HOME/PDK_GPDK45}}"

mkdir -p work_sim reports/sim

PLUSARGS=""
if [ "$VCD_OPT" = "vcd" ]; then
    PLUSARGS="+DUMP_VCD"
fi

run_one() {
    local tb="$1"
    local log="reports/sim/${tb}_${MODE}.log"
    echo ">>> [XCELIUM] Running $tb (mode=$MODE) ..."

    if [ "$MODE" = "rtl" ]; then
        xrun -64bit -v2001 +access+rwc -incdir rtl \
            -f rtl/filelist_soc.f \
            sim/sram_2k_macro.v \
            "sim/${tb}.v" \
            -top "$tb" \
            -timescale 1ns/1ps \
            $PLUSARGS \
            -xmlibdirname "work_sim/xcelium_${tb}_${MODE}.d" \
            -log "$log"
    elif [ "$MODE" = "syn" ]; then
        xrun -64bit +access+rwc +define+GATE_SIM \
            "$PDK_DIR/lib/slow_vdd1v0_basiccells.v" \
            sim/sram_2k_macro.v \
            outputs/soc_syn.v \
            "sim/${tb}.v" \
            -top "$tb" \
            -timescale 1ns/1ps \
            $PLUSARGS \
            -xmlibdirname "work_sim/xcelium_${tb}_${MODE}.d" \
            -log "$log"
    elif [ "$MODE" = "pnr" ]; then
        xrun -64bit +access+rwc +define+GATE_SIM \
            "$PDK_DIR/lib/slow_vdd1v0_basiccells.v" \
            sim/sram_2k_macro.v \
            outputs/soc_top_final_pr.v \
            "sim/${tb}.v" \
            -top "$tb" \
            -timescale 1ns/1ps \
            $PLUSARGS \
            -xmlibdirname "work_sim/xcelium_${tb}_${MODE}.d" \
            -log "$log"
    else
        echo "Unsupported mode: $MODE (use rtl|syn|pnr)" >&2
        exit 2
    fi
}

case "$TEST" in
    full) run_one tb_soc_full ;;
    boot) run_one tb_soc_bootloader ;;
    all)
        run_one tb_soc_full
        run_one tb_soc_bootloader
        ;;
    *)
        echo "Usage: $0 [full|boot|all] [rtl|syn|pnr] [vcd]" >&2
        exit 2
        ;;
esac

echo "[+] Xcelium simulation(s) complete! Logs in reports/sim/"
