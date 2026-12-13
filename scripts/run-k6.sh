#!/usr/bin/env bash
# 사용법: scripts/run-k6.sh <smoke|baseline|step|steady> <결과이름>
#   예) scripts/run-k6.sh step step-cache-on
#   steady 는 VUS=30 DURATION=10m 처럼 앞에 붙여서 조절
set -euo pipefail
PROFILE="$1"; TESTID="$2"
ROOT=$(cd "$(dirname "$0")/.." && pwd)
LB=$(terraform -chdir="$ROOT/terraform" output -raw lb_ip)
MON=$(terraform -chdir="$ROOT/terraform" output -raw mon_ip)
K6=$(terraform -chdir="$ROOT/terraform/sandbox" output -raw k6_ip)

tar -C "$ROOT/load" -cf - . | ssh ubuntu@"$K6" 'mkdir -p ~/k6/results && tar -C ~/k6 -xf -'
echo "== k6 $PROFILE ($TESTID) 시작 $(date '+%H:%M:%S') KST"
ssh ubuntu@"$K6" "cd ~/k6 && \
  K6_PROMETHEUS_RW_SERVER_URL=http://$MON:9090/api/v1/write \
  K6_PROMETHEUS_RW_TREND_AS_NATIVE_HISTOGRAM=true \
  k6 run -q -o experimental-prometheus-rw --tag testid=$TESTID-$(date +%H%M) \
    -e BASE_URL=http://$LB -e PROFILE=$PROFILE -e TESTID=$TESTID \
    -e VUS=${VUS:-30} -e DURATION=${DURATION:-10m} lg.js" \
  || { rc=$?; if [ $rc -eq 99 ]; then echo "  ⚠️ SLO 합격선을 넘은 구간이 있었어 (결과는 그대로 저장돼)"; else echo "  ❌ k6 가 중간에 멈췄어 (종료 코드 $rc), 결과 없음"; exit $rc; fi; }
echo "== 끝 $(date '+%H:%M:%S') KST"
mkdir -p "$ROOT/evidence/perf"
scp -q ubuntu@"$K6":k6/results/"$TESTID".json "$ROOT/evidence/perf/"
echo "   → evidence/perf/$TESTID.json"
