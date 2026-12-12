#!/usr/bin/env bash
# 대시보드 API 를 app 서버들에 배치하고 임시 직원(lg-placeholder)과 교대한다.
# 사용법: 저장소 어디서든  scripts/deploy-api.sh
# 필요: VPN, ~/.leakguard.env (APP_DB_PASSWORD). 비밀번호는 서버의 /etc/leakguard/api.env (root 600) 에만 들어간다.
set -euo pipefail
cd "$(dirname "$0")/../terraform"
: "${APP_DB_PASSWORD:?source ~/.leakguard.env 를 먼저 하세요}"
APPS=$(terraform output -json app_ips | grep -oE '[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+')

for h in $APPS; do
  echo "== $h"
  echo "  [1/5] 코드 보내기"
  tar -C ../app/api --exclude='__pycache__' --exclude='venv' -cf - . \
    | ssh ubuntu@"$h" 'sudo mkdir -p /opt/leakguard/api && sudo tar -C /opt/leakguard/api -xf -'

  echo "  [2/5] 실행 계정(leakguard)과 파이썬 환경 (처음이면 1~2분)"
  ssh ubuntu@"$h" 'id leakguard >/dev/null 2>&1 || sudo useradd --system --no-create-home --shell /usr/sbin/nologin leakguard
    [ -x /opt/leakguard/api/venv/bin/pip ] || sudo python3 -m venv /opt/leakguard/api/venv
    sudo /opt/leakguard/api/venv/bin/pip install -q -r /opt/leakguard/api/requirements.txt'

  echo "  [3/5] 비밀 파일 (root 600)"
  printf 'DB_HOST=192.168.77.10\nDB_USER=lg_app\nDB_PASSWORD=%s\n' "$APP_DB_PASSWORD" \
    | ssh ubuntu@"$h" 'sudo mkdir -p /etc/leakguard && sudo tee /etc/leakguard/api.env >/dev/null && sudo chown root:root /etc/leakguard/api.env && sudo chmod 600 /etc/leakguard/api.env'

  echo "  [4/5] 근무표 등록, 임시 직원 퇴근"
  ssh ubuntu@"$h" 'sudo tee /etc/systemd/system/lg-api.service >/dev/null' < ../config/app/lg-api.service
  ssh ubuntu@"$h" 'sudo systemctl disable --now lg-placeholder >/dev/null 2>&1 || true
    sudo systemctl daemon-reload
    sudo systemctl enable lg-api >/dev/null 2>&1
    sudo systemctl restart lg-api'

  echo "  [5/5] 확인"
  sleep 3
  ssh ubuntu@"$h" 'echo -n "  healthz: "; curl -s localhost:8000/healthz
    curl -s -o /dev/null -w "  /api/teams/cost: %{http_code}\n" localhost:8000/api/teams/cost'
done
