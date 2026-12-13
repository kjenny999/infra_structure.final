#!/usr/bin/env bash
# 훈련 시각 기록. 사용법: scripts/mark.sh <폴더> <단계> "<설명>"
#   폴더 예: scenarios/s4-key-leak/before   단계: 주입 | 영향 | 감지 | 완화 | 복구
set -euo pipefail
dir="$1"; kind="$2"; shift 2
mkdir -p "$dir"; f="$dir/timeline.csv"
[ -f "$f" ] || echo "time_kst,time_utc,kind,note" > "$f"
line="$(date '+%F %T'),$(date -u '+%FT%TZ'),$kind,$*"
echo "$line" >> "$f"; echo "  ⏱ $line"
