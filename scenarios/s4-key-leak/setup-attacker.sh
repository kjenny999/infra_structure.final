#!/usr/bin/env bash
# attacker 서버 준비: 공격 대본 + cs 라이브러리 + "유출된 키"(root 600). 훈련 뒤 remove 로 키 삭제.
# 사용법: setup-attacker.sh [remove]
set -euo pipefail
ROOT=$(cd "$(dirname "$0")/../.." && pwd)
A=$(terraform -chdir="$ROOT/terraform/sandbox" output -raw attacker_ip)
if [ "${1:-}" = "remove" ]; then
  ssh ubuntu@"$A" 'sudo rm -f /etc/leakguard/attacker.env'; echo "  attacker 의 키 삭제"; exit 0
fi
: "${TF_VAR_api_key:?source ~/.leakguard.env}" "${TF_VAR_secret_key:?}" "${TF_VAR_shared_network_id:-}"
NET=$(grep -E '^shared_network_id' "$ROOT/terraform/terraform.tfvars" | grep -oE '"[^"]+"' | tr -d '"')
SUF=$(grep -E '^name_prefix' "$ROOT/terraform/terraform.tfvars" | grep -oE '"[^"]+"' | tr -d '"')
echo "== attacker $A"
ssh ubuntu@"$A" 'sudo mkdir -p /opt/attack && sudo tee /opt/attack/attack.py >/dev/null' < "$ROOT/scenarios/s4-key-leak/attack.py"
ssh ubuntu@"$A" '[ -x /opt/attack/venv/bin/python ] || sudo python3 -m venv /opt/attack/venv
  sudo /opt/attack/venv/bin/pip install -q "cs>=2.7"'
printf 'CS_ENDPOINT=https://dku.kloud.zone/client/api\nCS_API_KEY=%s\nCS_SECRET_KEY=%s\nNETWORK_ID=%s\nSUFFIX=%s\n' \
  "$TF_VAR_api_key" "$TF_VAR_secret_key" "$NET" "$SUF" | "$ROOT/scripts/put-secret.sh" "$A" /etc/leakguard/attacker.env
ssh ubuntu@"$A" 'sudo bash -c "set -a; . /etc/leakguard/attacker.env; set +a; /opt/attack/venv/bin/python /opt/attack/attack.py recon"'
