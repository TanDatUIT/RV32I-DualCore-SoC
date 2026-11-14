#!/usr/bin/env bash
# ==============================================================================
# sweep_vm1_frequencies.sh - Multi-Frequency Synthesis Sweep Loop on vm1
# Project : SoC Physical Design Final Project (Cadence GPDK 45nm)
# Usage   : ./scripts/sweep_vm1_frequencies.sh
# ==============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
cd "$PROJECT_ROOT"

FREQS=("100.0:10.0" "150.0:6.667" "200.0:5.0" "250.0:4.0")
TABLE_FILE="reports/syn/frequency_sweep_summary.md"
mkdir -p reports/syn

echo "================================================================================"
echo " MULTI-FREQUENCY ASIC SYNTHESIS SWEEP LOOP (Cadence Genus GPDK 45nm)"
echo "================================================================================"

echo "# Bảng Khảo Sát Tần Số Đa Kịch Bản (Cadence Genus GPDK45)" > "$TABLE_FILE"
echo "" >> "$TABLE_FILE"
echo "| Kịch bản | Tần số (MHz) | Chu kỳ (ns) | Trạng thái Genus | WNS (ns) | TNS (ns) | Diện tích Cell (µm²) | Công suất (mW) |" >> "$TABLE_FILE"
echo "| :--- | :---: | :---: | :---: | :---: | :---: | :---: | :---: |" >> "$TABLE_FILE"

for item in "${FREQS[@]}"; do
    FREQ="${item%%:*}"
    PERIOD="${item##*:}"
    echo ""
    echo ">>> [LOOP] Running Synthesis for Clock Target: $FREQ MHz (Period: $PERIOD ns) ..."
    
    export SOC_CLK_PERIOD="$PERIOD"
    
    # Run Genus
    genus -no_gui -files scripts/run_genus_soc.tcl -log "work_syn/genus_${FREQ}MHz.log" < /dev/null
    
    # Archive reports for this frequency
    FREQ_RPT_DIR="reports/syn/run_${FREQ}MHz"
    mkdir -p "$FREQ_RPT_DIR"
    cp -f reports/syn/*.rpt "$FREQ_RPT_DIR/" 2>/dev/null || true
    
    # Extract QoR metrics
    QOR_FILE="reports/syn/qor.rpt"
    AREA_FILE="reports/syn/area.rpt"
    PWR_FILE="reports/syn/power.rpt"
    
    WNS="N/A"
    TNS="N/A"
    AREA="N/A"
    POWER="N/A"
    
    if [ -f "$QOR_FILE" ]; then
        WNS=$(grep -A 5 "Cost" "$QOR_FILE" | grep "clk" | awk '{print $2}' || echo "N/A")
        TNS=$(grep -A 5 "Cost" "$QOR_FILE" | grep "clk" | awk '{print $3}' || echo "N/A")
    fi
    if [ -f "$AREA_FILE" ]; then
        AREA=$(grep "Total Area" "$AREA_FILE" | head -n 1 | awk '{print $5}' || echo "N/A")
    fi
    if [ -f "$PWR_FILE" ]; then
        POWER=$(grep "Total Power" "$PWR_FILE" | head -n 1 | awk '{print $4}' || echo "N/A")
    fi
    
    echo "| $FREQ MHz | $FREQ | $PERIOD | Xong | $WNS | $TNS | $AREA | $POWER |" >> "$TABLE_FILE"
    echo ">>> [RESULT] $FREQ MHz -> WNS: $WNS ns, TNS: $TNS ns, Area: $AREA um2, Power: $POWER mW"
done

echo ""
echo "================================================================================"
echo "[+] Frequency sweep loop completed! Summary written to: $TABLE_FILE"
echo "================================================================================"
cat "$TABLE_FILE"
