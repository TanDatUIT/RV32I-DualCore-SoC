#!/usr/bin/env bash
# =============================================================================
# verify_uvm_evidence.sh
# Kiem tra va tong hop bang chung kiem chung chuc nang (Functional Verification)
# tu log va bao cao coverage that trong uvm/sim/logs/ va uvm/sim/cov/.
#
# Khong chay mo phong o local; chi phan tich file log/report co san.
#
# Usage:
#   ./uvm/scripts/verify_uvm_evidence.sh        # In bang mau cho terminal
#   ./uvm/scripts/verify_uvm_evidence.sh --md   # Xuat bang Markdown sach
# =============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SIM_DIR="$(cd "${SCRIPT_DIR}/../sim" && pwd)"
LOG_DIR="${SIM_DIR}/logs"
COV_DIR="${SIM_DIR}/cov"

MD_MODE=0
if [ "${1:-}" = "--md" ]; then
    MD_MODE=1
elif [ -n "${1:-}" ]; then
    echo "Usage: $0 [--md]" >&2
    exit 2
fi

TESTS=(
    "soc_full_selfcheck_test:101"
    "soc_bootloader_test:202"
    "soc_random_stress_test:301"
    "soc_random_stress_test:302"
    "soc_random_stress_test:303"
    "soc_cov_closure_test:401"
)

PASS_COUNT=0
FAIL_COUNT=0
SVA_FAIL_TOTAL=0

print_hdr() {
    if [ "${MD_MODE}" -eq 1 ]; then
        printf "\n## %s\n\n" "$1"
    else
        printf "\n==================================================================\n"
        printf "  %s\n" "$1"
        printf "==================================================================\n"
    fi
}

# 1. Kiem tra 6 luot regression log
print_hdr "1. Ket qua 6 luot UVM Regression (${LOG_DIR})"

if [ "${MD_MODE}" -eq 1 ]; then
    printf "| Test | Seed | UVM_ERROR | UVM_FATAL | Mismatches | Ket qua |\n"
    printf "|---|---:|---:|---:|---:|---|\n"
else
    printf "%-26s %-6s %-10s %-10s %-11s %-10s\n" \
        "Test" "Seed" "UVM_ERROR" "UVM_FATAL" "Mismatches" "Status"
    printf "%-26s %-6s %-10s %-10s %-11s %-10s\n" \
        "--------------------------" "------" "----------" "----------" "-----------" "----------"
fi

for entry in "${TESTS[@]}"; do
    test_name="${entry%%:*}"
    seed="${entry##*:}"
    log_file="${LOG_DIR}/${test_name}_cov_s${seed}.log"

    if [ ! -f "${log_file}" ]; then
        uvm_err="N/A"
        uvm_fat="N/A"
        mism="N/A"
        status="MISSING"
        FAIL_COUNT=$((FAIL_COUNT + 1))
    else
        uvm_err="$(awk '/UVM_ERROR[[:space:]]*:/ {v=$NF} END {print (v==""?"N/A":v)}' "${log_file}")"
        uvm_fat="$(awk '/UVM_FATAL[[:space:]]*:/ {v=$NF} END {print (v==""?"N/A":v)}' "${log_file}")"
        mism="$(awk '/Total Mismatches[[:space:]]*:/ {v=$NF} END {print (v==""?"N/A":v)}' "${log_file}")"
        if grep -q "\[UVM TEST PASSED\]" "${log_file}" \
            && [ "${uvm_err}" = "0" ] \
            && [ "${uvm_fat}" = "0" ] \
            && [ "${mism}" = "0" ]; then
            status="PASS"
            PASS_COUNT=$((PASS_COUNT + 1))
        else
            status="FAIL"
            FAIL_COUNT=$((FAIL_COUNT + 1))
        fi
    fi

    if [ "${MD_MODE}" -eq 1 ]; then
        printf "| \`%s\` | %s | %s | %s | %s | **%s** |\n" \
            "${test_name}" "${seed}" "${uvm_err}" "${uvm_fat}" "${mism}" "${status}"
    else
        printf "%-26s %-6s %-10s %-10s %-11s %-10s\n" \
            "${test_name}" "${seed}" "${uvm_err}" "${uvm_fat}" "${mism}" "${status}"
    fi
done

# 2. Tong hop Coverage tu cov_summary.rpt
print_hdr "2. Tong hop Coverage (cov/cov_summary.rpt)"
SUMMARY_RPT="${COV_DIR}/cov_summary.rpt"
if [ -f "${SUMMARY_RPT}" ]; then
    if [ "${MD_MODE}" -eq 1 ]; then
        printf "| Metric | Bins | Hits | Misses | Coverage |\n"
        printf "|---|---:|---:|---:|---:|\n"
        awk '
            /^[[:space:]]+(Assertions|Branches|Conditions|Covergroups|Covergroup Bins|Directives|Expressions|FSM States|FSM Transitions|Statements|Toggles)[[:space:]]+/ {
                line=$0
                sub(/^[[:space:]]+/, "", line)
                n=split(line, a, /[[:space:]]+/)
                cov=a[n]; miss=a[n-2]; hits=a[n-3]; bins=a[n-4]
                name=""
                for (i=1; i<=n-5; i++) name = (name=="" ? a[i] : name " " a[i])
                printf "| %s | %s | %s | %s | %s |\n", name, bins, hits, miss, cov
            }
            /^Total coverage \(filtered view\):/ {
                printf "| **Total coverage (filtered view)** | - | - | - | **%s** |\n", $NF
            }
        ' "${SUMMARY_RPT}"
    else
        awk '
            /Enabled Coverage/ || /----------------/ ||
            /^[[:space:]]+(Assertions|Branches|Conditions|Covergroups|Coverpoints|Covergroup Bins|Directives|Expressions|FSM States|FSM Transitions|Statements|Toggles)/ ||
            /^Total coverage/ || /^Start time:/ { print }
        ' "${SUMMARY_RPT}"
    fi
else
    echo "[ERROR] Khong tim thay ${SUMMARY_RPT}" >&2
    FAIL_COUNT=$((FAIL_COUNT + 1))
fi

# 3. Chi tiet 8 Functional Covergroups tu cov_func_details.rpt
print_hdr "3. Chi tiet 8 Functional Covergroups (cov/cov_func_details.rpt)"
FUNC_RPT="${COV_DIR}/cov_func_details.rpt"
if [ -f "${FUNC_RPT}" ]; then
    if [ "${MD_MODE}" -eq 1 ]; then
        printf "| Covergroup | Coverage | Covered/Total Bins | Status |\n"
        printf "|---|---:|---:|---|\n"
    else
        printf "%-24s %-10s %-18s %-12s\n" "Covergroup" "Coverage" "Covered/Total" "Status"
        printf "%-24s %-10s %-18s %-12s\n" "------------------------" "----------" "------------------" "------------"
    fi
    awk -v md="${MD_MODE}" '
        /^[[:space:]]*TYPE \/soc_uvm_pkg\/soc_coverage\// {
            cg=$2
            sub(/.*\//, "", cg)
            if (seen[cg]++) next
            metric=$3
            status=$NF
            getline
            cov_bins=$3
            tot_bins=$4
            if (md == 1) {
                printf "| `%s` | %s | %s / %s | %s |\n", cg, metric, cov_bins, tot_bins, status
            } else {
                printf "%-24s %-10s %-18s %-12s\n", cg, metric, cov_bins " / " tot_bins, status
            }
        }
    ' "${FUNC_RPT}"
else
    echo "[ERROR] Khong tim thay ${FUNC_RPT}" >&2
    FAIL_COUNT=$((FAIL_COUNT + 1))
fi

# 4. Chi tiet 11 SVA Assertions tu cov_assert_details.rpt
print_hdr "4. Chi tiet 11 SVA Assertions (cov/cov_assert_details.rpt)"
ASSERT_RPT="${COV_DIR}/cov_assert_details.rpt"
if [ -f "${ASSERT_RPT}" ]; then
    if [ "${MD_MODE}" -eq 1 ]; then
        printf "| SVA Assertion | Failures | Pass Count |\n"
        printf "|---|---:|---:|\n"
    else
        printf "%-44s %-10s %-10s\n" "SVA Assertion" "Failures" "Pass Count"
        printf "%-44s %-10s %-10s\n" "--------------------------------------------" "----------" "----------"
    fi
    awk -v md="${MD_MODE}" '
        /^ASSERTION RESULTS:/ { in_res=1; next }
        in_res && /^\/tb_soc_uvm_top\/u_soc_top\/u_soc_sva\// {
            name=$1
            sub(/.*\//, "", name)
            getline
            getline
            fails=$1
            passes=$2
            if (md == 1) {
                printf "| `%s` | %s | %s |\n", name, fails, passes
            } else {
                printf "%-44s %-10s %-10s\n", name, fails, passes
            }
        }
    ' "${ASSERT_RPT}"
    SVA_FAIL_TOTAL="$(awk '
        /^ASSERTION RESULTS:/ { in_res=1; next }
        in_res && /^\/tb_soc_uvm_top\/u_soc_top\/u_soc_sva\// {
            getline; getline; total += $1
        }
        END { print total + 0 }
    ' "${ASSERT_RPT}")"
    if [ "${SVA_FAIL_TOTAL}" -ne 0 ]; then
        FAIL_COUNT=$((FAIL_COUNT + 1))
    fi
else
    echo "[ERROR] Khong tim thay ${ASSERT_RPT}" >&2
    FAIL_COUNT=$((FAIL_COUNT + 1))
fi

# 5. Ket luan
print_hdr "5. Ket luan tong the"
if [ "${FAIL_COUNT}" -eq 0 ]; then
    echo "[VERIFIED PASS] ${PASS_COUNT}/${#TESTS[@]} tests PASS | SVA failures = ${SVA_FAIL_TOTAL} | Bang chung day du."
    exit 0
else
    echo "[VERIFIED FAIL] ${PASS_COUNT}/${#TESTS[@]} tests PASS | Co ${FAIL_COUNT} muc loi/thieu | SVA failures = ${SVA_FAIL_TOTAL}." >&2
    exit 1
fi
