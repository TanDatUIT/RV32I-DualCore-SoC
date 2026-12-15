#!/usr/bin/env bash
# ==============================================================================
# run_fp7_screen.sh - Run FP7_opt_u65 (PnR + LEC + Tempus + Voltus) on vm1
# Safe: writes only to FP7_opt_u65, leaves FP6_icg_u65 untouched.
# ==============================================================================
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SOC_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
cd "$SOC_ROOT"

export PDK="${PDK:-$HOME/PDK_GPDK45}"
export PDK_ROOT="$PDK"
export SOC_ROOT="$SOC_ROOT"
export SOC_RUN_TAG="FP7_opt_u65"
export SOC_UTIL="0.65"
export SOC_NETLIST="$SOC_ROOT/outputs/soc_syn_icg.v"
export SOC_SDC="$SOC_ROOT/outputs/soc_syn_icg.sdc"

WORK="$SOC_ROOT/work_pnr/area_sweep/$SOC_RUN_TAG"
OUT_DIR="$SOC_ROOT/outputs/area_sweep/$SOC_RUN_TAG"
RPT_DIR="$SOC_ROOT/reports/pnr/area_sweep/$SOC_RUN_TAG"
STAT="$WORK/fp7_screen_status.txt"

mkdir -p "$WORK" "$OUT_DIR" "$RPT_DIR/tempus_nominal" "$RPT_DIR/voltus"
: > "$STAT"

log_step() {
    echo "[$(date '+%Y-%m-%d %H:%M:%S')] $1" | tee -a "$STAT"
}

log_step "START FP7_opt_u65 (Innovus -> LEC -> Tempus -> Voltus)"

# 1. Innovus PnR
log_step "STAGE_1_INNOVUS_START"
innovus -no_gui -files "$SOC_ROOT/scripts/run_innovus_fp7_opt.tcl" \
    -log "$WORK/innovus_FP7_opt_u65.log" < /dev/null \
    > "$WORK/stdout_FP7_opt_u65.log" 2>&1
RC_INV=$?
log_step "STAGE_1_INNOVUS_DONE rc=$RC_INV"

if [ $RC_INV -ne 0 ] || [ ! -f "$OUT_DIR/soc_top_pnr_lec.v" ] || [ ! -f "$OUT_DIR/soc_top.spef" ]; then
    log_step "ABORT: Innovus failed or missing outputs"
    exit 1
fi

# 2. Conformal LEC
log_step "STAGE_2_LEC_START"
LEC_REVISED="$OUT_DIR/soc_top_pnr_lec.v" \
LEC_LOG="$RPT_DIR/lec_rtl2fp7_opt.log" \
lec -xl -nogui -dofile "$SOC_ROOT/scripts/run_lec.do" < /dev/null \
    > "$WORK/stdout_lec_FP7.log" 2>&1
RC_LEC=$?
log_step "STAGE_2_LEC_DONE rc=$RC_LEC"

# 3. Tempus 23.14 2-View MMMC Nominal
log_step "STAGE_3_TEMPUS_START"
TEMPUS_BIN="/home/eda/cadence/SSV231/tools/bin/tempus"
[ -x "$TEMPUS_BIN" ] || TEMPUS_BIN="$(command -v tempus)"
TEMPUS_NETLIST="$OUT_DIR/soc_top_pnr_lec.v" \
TEMPUS_SPEF="$OUT_DIR/soc_top.spef" \
TEMPUS_RPT_DIR="$RPT_DIR/tempus_nominal" \
TEMPUS_DERATE=0 \
"$TEMPUS_BIN" -no_gui -files "$SOC_ROOT/scripts/run_tempus_soc.tcl" \
    -log "$RPT_DIR/tempus_nominal.log" < /dev/null \
    > "$WORK/stdout_tempus_FP7.log" 2>&1
RC_TMP=$?
log_step "STAGE_3_TEMPUS_DONE rc=$RC_TMP"

# 4. Voltus 23.14 Static IR-Drop
log_step "STAGE_4_VOLTUS_START"
VOLTUS_BIN="/home/eda/cadence/SSV231/tools/bin/voltus"
[ -x "$VOLTUS_BIN" ] || VOLTUS_BIN="$(command -v voltus)"
VOLTUS_TAG="fp7_opt_u65" \
VOLTUS_NETLIST="$OUT_DIR/soc_top_final_pr.v" \
VOLTUS_DEF="$OUT_DIR/soc_top_final.def" \
VOLTUS_SDC="$SOC_SDC" \
VOLTUS_SPEF="$OUT_DIR/soc_top.spef" \
VOLTUS_OUT_DIR="$RPT_DIR/voltus" \
VOLTUS_PGV_DIR="$SOC_ROOT/reports/pnr/voltus/pgv_lib" \
"$VOLTUS_BIN" -nowin -files "$SOC_ROOT/scripts/run_voltus_standalone.tcl" \
    -log "$WORK/voltus_FP7.log" < /dev/null \
    > "$WORK/stdout_voltus_FP7.log" 2>&1
RC_VOL=$?
log_step "STAGE_4_VOLTUS_DONE rc=$RC_VOL"

log_step "ALL_DONE (INV=$RC_INV LEC=$RC_LEC TMP=$RC_TMP VOL=$RC_VOL)"
