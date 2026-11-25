#!/usr/bin/env bash
# =============================================================================
# pull_vm2_logs.sh - Pull QuestaSim UVM logs and coverage reports from vm2:~/RV32I
# NOTE: Uses base64-wrapped tar between explicit sentinels over vm2 SSH pipe
#       (NEVER scp; immune to vm2 .bashrc banner text on stdout).
# Usage:
#   ./uvm/scripts/pull_vm2_logs.sh             # pulls logs/ and cov/*.rpt
#   ./uvm/scripts/pull_vm2_logs.sh --with-ucdb # also pulls *.ucdb databases
# =============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LOCAL_SIM_DIR="$(cd "${SCRIPT_DIR}/../sim" && pwd)"
WITH_UCDB="${1:-}"

START_MARK="===RV32I_TAR_B64_START==="
END_MARK="===RV32I_TAR_B64_END==="

mkdir -p "${LOCAL_SIM_DIR}/logs" "${LOCAL_SIM_DIR}/cov"

TMP_RAW="$(mktemp)"
TMP_B64="$(mktemp)"
trap 'rm -f "${TMP_RAW}" "${TMP_B64}"' EXIT

echo "=================================================================="
echo "  Pulling UVM logs & coverage reports from vm2:~/RV32I/uvm/sim"
echo "  Destination: ${LOCAL_SIM_DIR}"
echo "=================================================================="

if [ "${WITH_UCDB}" = "--with-ucdb" ]; then
    TAR_EXCLUDES=""
else
    TAR_EXCLUDES='--exclude=*.ucdb'
fi

vm2 "cd ~/RV32I/uvm/sim && items=\"\"; [ -d logs ] && items=\"\$items logs\"; [ -d cov ] && items=\"\$items cov\"; if [ -z \"\$items\" ]; then echo 'No logs/cov found on vm2' >&2; exit 1; fi; echo '${START_MARK}'; tar ${TAR_EXCLUDES} -czf - \$items | base64; echo '${END_MARK}'" \
| tr -d '\r' > "${TMP_RAW}"

if ! grep -qxF "${START_MARK}" "${TMP_RAW}" || ! grep -qxF "${END_MARK}" "${TMP_RAW}"; then
    echo "[ERROR] Missing transfer sentinel(s) in vm2 output (check vm2 connection or remote logs/cov)." >&2
    exit 1
fi

awk -v s="${START_MARK}" -v e="${END_MARK}" '
    $0 == s { in_blk = 1; next }
    $0 == e { in_blk = 0; exit }
    in_blk  { print }
' "${TMP_RAW}" > "${TMP_B64}"

if [ ! -s "${TMP_B64}" ]; then
    echo "[ERROR] Empty base64 payload between transfer sentinels." >&2
    exit 1
fi

base64 -d "${TMP_B64}" | tar -xzf - -C "${LOCAL_SIM_DIR}"

echo "[OK] Pulled files into ${LOCAL_SIM_DIR}:"
ls -lh "${LOCAL_SIM_DIR}/logs" 2>/dev/null || true
ls -lh "${LOCAL_SIM_DIR}/cov"  2>/dev/null || true
