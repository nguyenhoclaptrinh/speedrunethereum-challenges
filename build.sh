#!/bin/bash
set -e

TARGET="23120308"

echo "=== ĐANG BIÊN DỊCH BÁO CÁO (LƯỢT 1) ==="
xelatex -interaction=nonstopmode ${TARGET}.tex

echo "=== ĐANG BIÊN DỊCH BÁO CÁO (LƯỢT 2) ==="
xelatex -interaction=nonstopmode ${TARGET}.tex

echo "=== DỌN DẸP FILE TẠM ==="
rm -f *.aux *.log *.out *.toc *.fls *.fdb_latexmk *.synctex.gz *.xdv

echo "=== HOÀN TẤT: ${TARGET}.pdf ĐÃ ĐƯỢC TẠO THÀNH CÔNG ==="
ls -lh ${TARGET}.pdf
