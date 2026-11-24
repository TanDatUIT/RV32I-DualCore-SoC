#!/usr/bin/env bash
# =============================================================================
# run_remote.sh - Chay flow tren server EDA vm1 (192.168.26.26)
#
#   ./scripts/run_remote.sh sim            # Xcelium RTL sim (full + bootloader)
#   ./scripts/run_remote.sh syn            # Genus 100 MHz Baseline
#   ./scripts/run_remote.sh syn_icg        # Genus 100 MHz + Clock Gating (ICG)
#   ./scripts/run_remote.sh sweep          # Genus sweep 250/200/150/100 MHz
#   ./scripts/run_remote.sh lec            # Conformal LEC (RTL vs outputs/soc_syn.v)
#   ./scripts/run_remote.sh pnr            # Innovus RTL->GDSII
#   ./scripts/run_remote.sh tempus         # Tempus 2-corner STA sign-off
#   ./scripts/run_remote.sh voltus         # IR-drop (rail engine trong Innovus)
#   ./scripts/run_remote.sh gls            # Xcelium Gate-Level Sim (Post-PnR)
#   ./scripts/run_remote.sh all            # sim + syn + lec + pnr + tempus
#   ./scripts/run_remote.sh status         # tail log + WNS/TNS
#
#   BG=1 ./scripts/run_remote.sh pnr       # chay nen (nohup)
# =============================================================================
set -euo pipefail

STAGE="${1:-status}"
HOST="${VM1_HOST:-vm1}"
REMOTE="${VM1_PROJ:-~/TanDat/Final_Project_SoC_datdat}"
BG="${BG:-0}"

remote_run() {
    local desc="$1"
    local cmd="$2"
    echo "[run] $desc"
    if [ "$BG" = "1" ]; then
        timeout 60 "$HOST" "cd $REMOTE && mkdir -p work_pnr work_syn && \
            nohup bash -lc '$cmd' > work_pnr/nohup_$desc.txt 2>&1 < /dev/null & echo started pid \$!"
    else
        timeout 0 "$HOST" "cd $REMOTE && $cmd"
    fi
}

case "$STAGE" in
    sim)
        remote_run xcelium_rtl \
          'export PDK=$HOME/PDK_GPDK45 && ./scripts/run_sim.sh all rtl'
        ;;
    syn)
        remote_run genus \
          'mkdir -p work_syn && export PDK=$HOME/PDK_GPDK45 && \
           genus -no_gui -files scripts/run_genus_soc.tcl -log work_syn/genus.log < /dev/null'
        ;;
    syn_icg)
        remote_run genus_icg \
          'mkdir -p work_syn && export PDK=$HOME/PDK_GPDK45 SOC_ENABLE_ICG=1 && \
           genus -no_gui -files scripts/run_genus_soc.tcl -log work_syn/genus_icg.log < /dev/null'
        ;;
    sweep)
        remote_run genus_sweep \
          'export PDK=$HOME/PDK_GPDK45 && ./scripts/sweep_vm1_frequencies.sh'
        ;;
    lec)
        remote_run conformal_lec \
          'mkdir -p reports/lec && export PDK=$HOME/PDK_GPDK45 && \
           lec -xl -nogui -dofile scripts/run_lec.do < /dev/null'
        ;;
    pnr)
        remote_run innovus \
          'mkdir -p work_pnr && export PDK=$HOME/PDK_GPDK45 && \
           innovus -no_gui -files scripts/run_innovus_soc.tcl -log work_pnr/innovus.log < /dev/null'
        ;;
    voltus)
        remote_run voltus \
          'export PDK=$HOME/PDK_GPDK45 && \
           innovus -no_gui -files scripts/run_voltus_irdrop.tcl -log reports/pnr/voltus.log < /dev/null'
        ;;
    tempus)
        remote_run tempus \
          'export PDK=$HOME/PDK_GPDK45 && \
           tempus -no_gui -files scripts/run_tempus_soc.tcl -log reports/pnr/tempus.log < /dev/null'
        ;;
    gls)
        remote_run xcelium_gls \
          'export PDK=$HOME/PDK_GPDK45 && ./scripts/run_sim.sh all pnr'
        ;;
    all)
        "$0" sim
        "$0" syn
        "$0" lec
        "$0" pnr
        "$0" tempus
        ;;
    status)
        timeout 60 "$HOST" "cd $REMOTE && \
            echo '=== sim logs'; tail -n 10 reports/sim/*.log 2>/dev/null || true; \
            echo '=== genus.log (tail)'; tail -15 work_syn/genus.log 2>/dev/null || true; \
            echo '=== innovus.log (tail)'; tail -15 work_pnr/innovus.log 2>/dev/null || true; \
            echo '=== outputs'; ls -l outputs 2>/dev/null || true; \
            echo '=== WNS/TNS'; grep -h -E 'WNS|TNS|Setup|Hold' reports/pnr/signoff/*.rpt 2>/dev/null | tail -20 || true"
        ;;
    *)
        echo "usage: $0 {sim|syn|syn_icg|sweep|lec|pnr|tempus|voltus|gls|all|status}" >&2
        exit 2
        ;;
esac
