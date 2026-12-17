#!/usr/bin/env bash
# =============================================================================
# run_vm2.sh - Compile and run QuestaSim UVM tests remotely on vm2:~/RV32I
# Usage:
#   ./uvm/scripts/run_vm2.sh full [run|coverage] [seed]
#   ./uvm/scripts/run_vm2.sh boot [run|coverage] [seed]
#   ./uvm/scripts/run_vm2.sh stress [run|coverage] [seed]
#   ./uvm/scripts/run_vm2.sh cov_closure [run|coverage] [seed]
#   ./uvm/scripts/run_vm2.sh regress
#   ./uvm/scripts/run_vm2.sh report_cov
#   ./uvm/scripts/run_vm2.sh compile
# =============================================================================
set -euo pipefail

TARGET="${1:-full}"
MODE="${2:-coverage}"
SEED="${3:-}"

case "${TARGET}" in
    full)
        SEED="${SEED:-101}"
        TEST_NAME="soc_full_selfcheck_test"
        CMD="make clean && make compile && make ${MODE} test_name=${TEST_NAME} seed=${SEED}"
        ;;
    boot)
        SEED="${SEED:-202}"
        TEST_NAME="soc_bootloader_test"
        CMD="make clean && make compile && make ${MODE} test_name=${TEST_NAME} seed=${SEED}"
        ;;
    stress)
        SEED="${SEED:-301}"
        TEST_NAME="soc_random_stress_test"
        CMD="make clean && make compile && make ${MODE} test_name=${TEST_NAME} seed=${SEED}"
        ;;
    cov_closure)
        SEED="${SEED:-401}"
        TEST_NAME="soc_cov_closure_test"
        CMD="make clean && make compile && make ${MODE} test_name=${TEST_NAME} seed=${SEED}"
        ;;
    regress)
        TEST_NAME="ALL (6-run coverage regression)"
        CMD="make clean && make regress"
        ;;
    report_cov)
        TEST_NAME="report_cov"
        CMD="make merge_cov && make report_cov"
        ;;
    compile)
        TEST_NAME="compile_only"
        CMD="make clean && make compile"
        ;;
    *)
        echo "Usage: $0 {full|boot|stress|cov_closure|regress|report_cov|compile} [run|coverage] [seed]"
        exit 1
        ;;
esac

echo "=================================================================="
echo "  Running QuestaSim UVM on vm2:~/RV32I"
echo "  Target : ${TARGET} (${TEST_NAME})"
echo "  Command: ${CMD}"
echo "=================================================================="

vm2 "cd ~/RV32I/uvm && source env.sh && cd sim && ${CMD}"
