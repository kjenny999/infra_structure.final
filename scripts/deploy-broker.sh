#!/usr/bin/env bash
# 열쇠 경비실(broker) 배치. 클라우드 키는 이 서버의 /etc/leakguard/broker.env (root 600) 에만 들어간다.
# 필요: VPN, ~/.leakguard.env (TF_VAR_api_key, TF_VAR_secret_key, WORKER_CLIENT_SECRET)
set -euo pipefail
cd "$(dirname "$0")/../terraform"
: "${TF_VAR_api_key:?}" "${TF_VAR_secret_key:?}" "${WORKER_CLIENT_SECRET:?source ~/.leakguard.env 를 먼저 하세요}"
B=$(terraform output -raw broker_ip)
echo "== broker $B"

echo "  [1/5] 코드 보내기"
tar -C ../app/broker --exclude='__pycache__' --exclude='venv' -cf - . \
  | ssh ubuntu@"$B" 'sudo mkdir -p /opt/leakguard/broker && sudo tar -C /opt/leakguard/broker -xf -'

echo "  [2/5] 거부 목록 채우기 (서비스 인프라 VM)"
DENY=$(terraform output -json infra_vm_names | grep -oE 'lg-[a-z0-9-]+' | sed 's/^/  - /')
{ sed '/^deny_vm_names:/,$d' ../app/broker/allowlist.yaml; echo "deny_vm_names:"; echo "$DENY"; } \
  | ssh ubuntu@"$B" 'sudo tee /opt/leakguard/broker/allowlist.yaml >/dev/null'

echo "  [3/5] 실행 계정, 파이썬 환경, 감사 로그 폴더 (처음이면 1~2분)"
ssh ubuntu@"$B" 'id leakguard >/dev/null 2>&1 || sudo useradd --system --no-create-home --shell /usr/sbin/nologin leakguard
  [ -x /opt/leakguard/broker/venv/bin/pip ] || sudo python3 -m venv /opt/leakguard/broker/venv
  sudo /opt/leakguard/broker/venv/bin/pip install -q -r /opt/leakguard/broker/requirements.txt
  sudo install -d -o leakguard -g leakguard -m 750 /var/log/leakguard'

echo "  [4/5] 비밀 (클라우드 키는 여기에만)"
printf 'CS_ENDPOINT=https://dku.kloud.zone/client/api\nCS_API_KEY=%s\nCS_SECRET_KEY=%s\nWORKER_CLIENT_SECRET=%s\nTOKEN_TTL=900\n' \
  "$TF_VAR_api_key" "$TF_VAR_secret_key" "$WORKER_CLIENT_SECRET" \
  | ../scripts/put-secret.sh "$B" /etc/leakguard/broker.env

echo "  [5/5] 근무표 등록"
ssh ubuntu@"$B" 'sudo tee /etc/systemd/system/lg-broker.service >/dev/null' < ../config/app/lg-broker.service
ssh ubuntu@"$B" 'sudo systemctl daemon-reload && sudo systemctl enable lg-broker >/dev/null 2>&1 && sudo systemctl restart lg-broker'
sleep 3
ssh ubuntu@"$B" 'echo -n "  healthz: "; curl -s localhost:9000/healthz'
