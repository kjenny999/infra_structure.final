#!/usr/bin/env bash
# 청소 직원(worker) 배치. 사용법: scripts/deploy-worker.sh [after|before]   (기본 after)
#  after : 키 없음, broker 경유, 장부는 VIP, fail-closed, 차단기
#  before: 키를 직접 보관, 장부는 db-1 직접, owner 태그로 판단, fail-open  ← 7단계 시나리오에서만
set -euo pipefail
MODE="${1:-after}"
cd "$(dirname "$0")/../terraform"
: "${WORKER_DB_PASSWORD:?source ~/.leakguard.env 를 먼저 하세요}"
W=$(terraform output -raw worker_ip)
B=$(terraform output -raw broker_ip)
DB1=$(terraform output -raw db_primary_ip)
echo "== worker $W (모드: $MODE)"

echo "  [1/5] 코드 보내기"
tar -C ../app/worker --exclude='__pycache__' --exclude='venv' -cf - . \
  | ssh ubuntu@"$W" 'sudo mkdir -p /opt/leakguard/worker && sudo tar -C /opt/leakguard/worker -xf -'

echo "  [2/5] 실행 계정, 파이썬 환경, CCTV 지표 폴더 권한"
ssh ubuntu@"$W" 'id leakguard >/dev/null 2>&1 || sudo useradd --system --no-create-home --shell /usr/sbin/nologin leakguard
  [ -x /opt/leakguard/worker/venv/bin/pip ] || sudo python3 -m venv /opt/leakguard/worker/venv
  sudo /opt/leakguard/worker/venv/bin/pip install -q -r /opt/leakguard/worker/requirements.txt
  sudo chgrp leakguard /var/lib/prometheus/node-exporter && sudo chmod g+w /var/lib/prometheus/node-exporter'

echo "  [3/5] 비밀 (모드별)"
if [ "$MODE" = "before" ]; then
  : "${TF_VAR_api_key:?}" "${TF_VAR_secret_key:?}"
  printf 'SECURITY_MODE=before\nDB_HOST=%s\nDB_USER=lg_worker\nDB_PASSWORD=%s\nCS_ENDPOINT=https://dku.kloud.zone/client/api\nCS_API_KEY=%s\nCS_SECRET_KEY=%s\nSCAN_INTERVAL=60\n' \
    "$DB1" "$WORKER_DB_PASSWORD" "$TF_VAR_api_key" "$TF_VAR_secret_key" \
    | ../scripts/put-secret.sh "$W" /etc/leakguard/worker.env
else
  : "${WORKER_CLIENT_SECRET:?}"
  printf 'SECURITY_MODE=after\nDB_HOST=192.168.77.10\nDB_USER=lg_worker\nDB_PASSWORD=%s\nBROKER_URL=http://%s:9000\nWORKER_CLIENT_SECRET=%s\nSCAN_INTERVAL=60\nIDLE_MINUTES=10\nBREAKER_MAX_PER_MIN=3\n' \
    "$WORKER_DB_PASSWORD" "$B" "$WORKER_CLIENT_SECRET" \
    | ../scripts/put-secret.sh "$W" /etc/leakguard/worker.env
fi

echo "  [4/5] 근무표 등록, 재시작"
ssh ubuntu@"$W" 'sudo tee /etc/systemd/system/lg-worker.service >/dev/null' < ../config/app/lg-worker.service
ssh ubuntu@"$W" 'sudo systemctl daemon-reload && sudo systemctl enable lg-worker >/dev/null 2>&1 && sudo systemctl restart lg-worker'

echo "  [5/5] 첫 바퀴 확인 (15초)"
sleep 15
ssh ubuntu@"$W" 'sudo journalctl -u lg-worker -n 4 --no-pager -o cat
  echo -n "  worker 에 클라우드 키가 있나: "; sudo grep -c "^CS_API_KEY=" /etc/leakguard/worker.env || true'
