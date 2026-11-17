#!/usr/bin/env bash
# =============================================================================
# pull_results.sh - Lấy outputs/reports từ vm1 về local
#
#   ./scripts/pull_results.sh
#
# Dùng tar qua stdout của ssh (scp hỏng vì banner .bashrc). Nếu banner lẫn vào
# đầu stream, script tự cắt phần trước magic byte của gzip (1f 8b 08).
# =============================================================================
set -euo pipefail

PROJ="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
HOST="${VM1_HOST:-vm1}"
REMOTE="${VM1_PROJ:-~/TanDat/Final_Project_SoC_datdat}"
TMP="$(mktemp /tmp/soc_pd_pull.XXXXXX.tgz)"

echo "[pull] $HOST:$REMOTE -> $PROJ"

timeout 180 "$HOST" "cd $REMOTE && \
    tar --ignore-failed-read -czf - outputs reports \$(ls work_syn/genus.log* work_pnr/innovus.log* 2>/dev/null) 2>/dev/null" \
    > "$TMP" || {
        rc=$?
        echo "[pull] FAILED (rc=$rc) - kiểm tra kết nối/LAN" >&2
        rm -f "$TMP"
        exit "$rc"
    }

python3 - "$TMP" <<'PY'
import sys
p = sys.argv[1]
data = open(p, 'rb').read()
magic = b'\x1f\x8b\x08'
off = data.find(magic)
if off < 0:
    sys.exit("payload is not gzip - server banner only?")
if off > 0:
    print(f"[pull] stripped {off} bytes of shell banner")
    open(p, 'wb').write(data[off:])
PY

tar -xzf "$TMP" -C "$PROJ"
rm -f "$TMP"

echo "[pull] xong:"
find "$PROJ/outputs" "$PROJ/reports" -maxdepth 2 -type f -printf '%10s  %p\n' 2>/dev/null | sort -k2
