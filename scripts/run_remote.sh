#!/usr/bin/env bash
# =============================================================================
# run_remote.sh - Chạy flow trên vm1
#
#   ./scripts/run_remote.sh syn            # Genus  -> outputs/soc_syn.v
#   ./scripts/run_remote.sh pnr            # Innovus RTL->GDSII
#   ./scripts/run_remote.sh voltus         # IR-drop (rail engine trong Innovus)
#   ./scripts/run_remote.sh tempus         # STA sign-off trên netlist + SPEF
#   ./scripts/run_remote.sh all            # syn + pnr
#   ./scripts/run_remote.sh status         # tail log + WNS/TNS
#
#   BG=1 ./scripts/run_remote.sh pnr       # chạy nền (nohup), trả về ngay
#
# License PD trên vm1 đã mở sẵn; PDK ở $HOME/PDK_GPDK45 (read-only).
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
    syn)
        remote_run genus \
          'mkdir -p work_syn && export PDK=$HOME/PDK_GPDK45 && \
           genus -no_gui -files scripts/run_genus_soc.tcl -log work_syn/genus.log < /dev/null'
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
    all)
        "$0" syn
        "$0" pnr
        ;;
    status)
        timeout 60 "$HOST" "cd $REMOTE && \
            echo '=== genus.log (tail)'; tail -15 work_syn/genus.log 2>/dev/null; \
            echo '=== innovus.log (tail)'; tail -15 work_pnr/innovus.log 2>/dev/null; \
            echo '=== outputs'; ls -l outputs 2>/dev/null; \
            echo '=== WNS/TNS'; grep -h -E 'WNS|TNS|Setup|Hold' reports/pnr/signoff/*.rpt 2>/dev/null | tail -20"
        ;;
    *)
        echo "usage: $0 {syn|pnr|voltus|tempus|all|status}" >&2
        exit 2
        ;;
esac
