#!/usr/bin/env bash
set -euo pipefail

DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$DIR"

OUT_PDF="BaoCao_DoAn_VM1_SoC_RV32I_NhomPDK_Classic.pdf"

echo ">>> [1/2] XeLaTeX pass 1 ..."
xelatex -interaction=nonstopmode -halt-on-error main.tex > build_pass1.log

echo ">>> [2/2] XeLaTeX pass 2 (TOC / LOF / LOT / TikZ overlay / refs) ..."
xelatex -interaction=nonstopmode -halt-on-error main.tex > build_pass2.log

if grep -qE "Label\(s\) may have changed|Rerun to get" main.log; then
  echo ">>> [3/3] XeLaTeX pass 3 (settle cross-references) ..."
  xelatex -interaction=nonstopmode -halt-on-error main.tex > build_pass3.log
fi

cp -f main.pdf "$OUT_PDF"
echo "[+] Build thanh cong: $DIR/$OUT_PDF"
pdfinfo "$OUT_PDF" 2>/dev/null | grep -E "Pages|Page size" || ls -lh "$OUT_PDF"
