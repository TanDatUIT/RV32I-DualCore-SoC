#!/usr/bin/env bash
# =============================================================================
# env.sh - Dynamic environment setup for Dual-Core RV32I SoC UVM Testbench
# Usage  : cd ~/RV32I/uvm && source env.sh   (safe to source from any directory)
# =============================================================================

export RV32I_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export UVM_TB_DIR="${RV32I_ROOT}/uvm"

echo "[env.sh] RV32I_ROOT = ${RV32I_ROOT}"
echo "[env.sh] UVM_TB_DIR = ${UVM_TB_DIR}"
