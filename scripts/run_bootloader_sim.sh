#!/usr/bin/env bash
# =============================================================================
# run_bootloader_sim.sh - Chay mo phong Xcelium cho In-Field UART Bootloader
# =============================================================================
set -euo pipefail

PROJ_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$PROJ_DIR"

mkdir -p work_sim

echo "[sim] Running In-Field Firmware Update simulation with Cadence Xcelium..."

xrun -64bit -v2001 \
    +access+rwc \
    -incdir rtl \
    -f rtl/filelist_soc.f \
    sim/sram_2k_macro.v \
    sim/tb_soc_bootloader.v \
    -top tb_soc_bootloader \
    -timescale 1ns/1ps \
    -log work_sim/bootloader_sim.log

echo "[sim] Simulation finished. Log saved to work_sim/bootloader_sim.log"
