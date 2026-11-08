#!/usr/bin/env bash
# =============================================================================
# push_to_server.sh - Đồng bộ project SoC PD lên vm1 (192.168.26.26)
#
# scp hỏng vì .bashrc của server in banner, nên dùng tar qua stdin của ssh
# (đúng cách đã dùng cho KLTN: vm1 'cat > file' < local).
#
#   ./scripts/push_to_server.sh
#   VM1_HOST=vm1 VM1_PROJ='~/TanDat/Final_Project_SoC_datdat' ./scripts/push_to_server.sh
#
# Chỉ chạy được trong LAN trường (192.168.26.x). Ngoài LAN sẽ timeout -> không
# retry, hoàn thiện code ở local rồi chạy lại sau.
# =============================================================================
set -euo pipefail

PROJ="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
HOST="${VM1_HOST:-vm1}"
REMOTE="${VM1_PROJ:-~/TanDat/Final_Project_SoC_datdat}"

echo "[push] local : $PROJ"
echo "[push] remote: $HOST:$REMOTE"

tar -C "$PROJ" -czf - \
    --exclude='./.git' \
    --exclude='./work_syn' \
    --exclude='./work_pnr' \
    --exclude='./outputs' \
    --exclude='./reports' \
    . \
  | timeout 120 "$HOST" "mkdir -p $REMOTE && tar -xzf - -C $REMOTE" || {
        rc=$?
        if [ "$rc" -eq 124 ]; then
            echo "[push] TIMEOUT: đang ngoài LAN trường hoặc vm1 không bật." >&2
        else
            echo "[push] FAILED (rc=$rc)" >&2
        fi
        exit "$rc"
    }

echo "[push] xong. Kiểm tra:"
timeout 60 "$HOST" "ls -1 $REMOTE; echo '--- rtl'; ls -1 $REMOTE/rtl"
