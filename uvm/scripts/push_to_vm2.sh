#!/usr/bin/env bash
# =============================================================================
# push_to_vm2.sh - Sync Dual-Core RV32I SoC + UVM testbench to vm2:~/RV32I
# NOTE: Uses tar over SSH pipe (NEVER scp, because vm2 .bashrc banner breaks scp).
# =============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd "${SCRIPT_DIR}/../.." && pwd)"
REMOTE_DIR="~/RV32I"

echo "=================================================================="
echo "  Pushing RV32I SoC + UVM Suite to vm2:${REMOTE_DIR}"
echo "  Source: ${PROJECT_ROOT}"
echo "=================================================================="

tar \
    --exclude='uvm/sim/work' \
    --exclude='uvm/sim/*.wlf' \
    --exclude='uvm/sim/*.ucdb' \
    --exclude='uvm/sim/transcript' \
    --exclude='uvm/sim/logs' \
    --exclude='uvm/sim/cov' \
    --exclude='reports' \
    --exclude='*.wlf' \
    --exclude='*.ucdb' \
    -czf - -C "${PROJECT_ROOT}" \
    rtl \
    firmware \
    sim/sram_2k_macro.v \
    docs/SOC_SPEC_FOR_UVM.md \
    uvm \
| vm2 "mkdir -p ${REMOTE_DIR} && tar -xzf - -C ${REMOTE_DIR}"

echo "[OK] Sync complete -> vm2:${REMOTE_DIR}"
