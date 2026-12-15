#!/usr/bin/env bash
# ==============================================================================
# run_step3_eco2.sh - Orchestrate 4-Stage Sign-off Flow for FP6_icg_eco2 on vm1
# Stages:
#   (a) Innovus 21.19 Targeted Slew/Timing ECO (scripts/eco_fp6_drv_tempus.tcl)
#   (b) Tempus 23.14 2-View MMMC STA (Nominal DERATE=0 + OCV +/-5% DERATE=1)
#   (c) Conformal LEC 24.10 (Golden RTL -> FP6_icg_eco2/soc_top_pnr_lec.v)
#   (d) Xcelium 24.03 Post-PnR GLS (tb_soc_full zero-delay)
# ==============================================================================
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SOC_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
cd "$SOC_ROOT"

export PDK="${PDK:-$HOME/PDK_GPDK45}"
export PDK_ROOT="$PDK"
export SOC_ROOT="$SOC_ROOT"
export SOC_SRC_TAG="FP6_icg_u65"
export SOC_RUN_TAG="FP6_icg_eco2"

WORK="$SOC_ROOT/work_pnr/area_sweep/$SOC_RUN_TAG"
OUT_DIR="$SOC_ROOT/outputs/area_sweep/$SOC_RUN_TAG"
RPT_DIR="$SOC_ROOT/reports/pnr/area_sweep/$SOC_RUN_TAG"
STAT="$WORK/step3_eco2_status.txt"

mkdir -p "$WORK" "$OUT_DIR" "$RPT_DIR/route" "$RPT_DIR/signoff" \
         "$RPT_DIR/tempus_nominal" "$RPT_DIR/tempus_ocv" "$SOC_ROOT/work_sim"
: > "$STAT"

log_step() {
    echo "[$(date '+%Y-%m-%d %H:%M:%S')] $1" | tee -a "$STAT"
}

log_step "START_STEP3_ECO2 (TAG=$SOC_RUN_TAG)"

# ------------------------------------------------------------------------------
# (a) Innovus 21.19 Targeted Slew/Timing ECO
# ------------------------------------------------------------------------------
log_step "STAGE_A_INNOVUS_START"
innovus -no_gui -files "$SOC_ROOT/scripts/eco_fp6_drv_tempus.tcl" \
    -log "$WORK/innovus_eco2.log" < /dev/null
RC_INV=$?
log_step "STAGE_A_INNOVUS_DONE rc=$RC_INV"
if [ $RC_INV -ne 0 ] || [ ! -f "$OUT_DIR/soc_top_pnr_lec.v" ] || [ ! -f "$OUT_DIR/soc_top.spef" ]; then
    log_step "ABORT_STAGE_A_FAILED"
    exit 1
fi

# ------------------------------------------------------------------------------
# (b1) Tempus 23.14 2-View MMMC - Nominal (TEMPUS_DERATE=0)
# ------------------------------------------------------------------------------
log_step "STAGE_B1_TEMPUS_NOMINAL_START"
TEMPUS_VIEW_FILE="$SOC_ROOT/scripts/soc_postcts.view" \
SOC_SDC_SETUP="$OUT_DIR/soc_postcts_setup.sdc" \
SOC_SDC_HOLD="$OUT_DIR/soc_postcts_hold.sdc" \
TEMPUS_NETLIST="$OUT_DIR/soc_top_pnr_lec.v" \
TEMPUS_SPEF="$OUT_DIR/soc_top.spef" \
TEMPUS_RPT_DIR="$RPT_DIR/tempus_nominal" \
TEMPUS_DERATE=0 \
tempus -no_gui -files "$SOC_ROOT/scripts/run_tempus_soc.tcl" \
    -log "$WORK/tempus_nominal.log" < /dev/null
RC_TNOM=$?
log_step "STAGE_B1_TEMPUS_NOMINAL_DONE rc=$RC_TNOM"

# ------------------------------------------------------------------------------
# (b2) Tempus 23.14 2-View MMMC - OCV +/-5% (TEMPUS_DERATE=1)
# ------------------------------------------------------------------------------
log_step "STAGE_B2_TEMPUS_OCV_START"
TEMPUS_VIEW_FILE="$SOC_ROOT/scripts/soc_postcts.view" \
SOC_SDC_SETUP="$OUT_DIR/soc_postcts_setup.sdc" \
SOC_SDC_HOLD="$OUT_DIR/soc_postcts_hold.sdc" \
TEMPUS_NETLIST="$OUT_DIR/soc_top_pnr_lec.v" \
TEMPUS_SPEF="$OUT_DIR/soc_top.spef" \
TEMPUS_RPT_DIR="$RPT_DIR/tempus_ocv" \
TEMPUS_DERATE=1 \
tempus -no_gui -files "$SOC_ROOT/scripts/run_tempus_soc.tcl" \
    -log "$WORK/tempus_ocv.log" < /dev/null
RC_TOCV=$?
log_step "STAGE_B2_TEMPUS_OCV_DONE rc=$RC_TOCV"

# ------------------------------------------------------------------------------
# (c) Conformal LEC 24.10 (Golden RTL -> FP6_icg_eco2/soc_top_pnr_lec.v)
# ------------------------------------------------------------------------------
log_step "STAGE_C_LEC_START"
LEC_REVISED="$OUT_DIR/soc_top_pnr_lec.v" \
LEC_LOG="$RPT_DIR/lec_rtl2fp6_eco2.log" \
lec -xl -nogui -dofile "$SOC_ROOT/scripts/run_lec.do" < /dev/null
RC_LEC=$?
log_step "STAGE_C_LEC_DONE rc=$RC_LEC"

# ------------------------------------------------------------------------------
# (d) Xcelium 24.03 Post-PnR GLS (tb_soc_full zero-delay)
# ------------------------------------------------------------------------------
log_step "STAGE_D_GLS_START"
xrun -64bit +access+rwc +define+GATE_SIM \
    -nospecify -notimingchecks \
    "$PDK/lib/slow_vdd1v0_basiccells.v" \
    sim/sram_2k_macro.v \
    "$OUT_DIR/soc_top_pnr_lec.v" \
    sim/tb_soc_full.v \
    -top tb_soc_full \
    -timescale 1ns/1ps \
    -xmlibdirname "$SOC_ROOT/work_sim/xcelium_tb_soc_full_fp6_eco2_pnr.d" \
    -log "$RPT_DIR/tb_soc_full_fp6_eco2_pnr.log"
RC_GLS=$?
log_step "STAGE_D_GLS_DONE rc=$RC_GLS"

log_step "ALL_STEP3_ECO2_FINISHED (INV=$RC_INV TNOM=$RC_TNOM TOCV=$RC_TOCV LEC=$RC_LEC GLS=$RC_GLS)"
