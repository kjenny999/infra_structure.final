#!/usr/bin/env bash
# Terraform 정적 분석 (Checkov). k6 서버(Ubuntu)의 파이썬 가상환경에서 실행한다.
# 보내는 것: terraform/ 의 코드만 (tfvars, tfstate, .terraform, plan 파일 제외)
# 사용법: scripts/run-checkov.sh <이름>   → evidence/static-analysis/checkov-<이름>.txt / .json
set -euo pipefail
ROOT=$(cd "$(dirname "$0")/.." && pwd)
K6=$(terraform -chdir="$ROOT/terraform/sandbox" output -raw k6_ip)
OUT="$ROOT/evidence/static-analysis/checkov-${1:-run}"
mkdir -p "$(dirname "$OUT")"

echo "== [1/3] 코드 보내기 (비밀 파일 제외)"
tar -C "$ROOT" --exclude='.terraform' --exclude='*.tfstate*' --exclude='terraform.tfvars' \
    --exclude='*.auto.tfvars' --exclude='tfplan' --exclude='plan.json' --exclude='.terraform.lock.hcl' -cf - terraform \
  | ssh ubuntu@"$K6" 'rm -rf ~/checkov-src && mkdir -p ~/checkov-src && tar -C ~/checkov-src -xf -'
ssh ubuntu@"$K6" 'cd ~/checkov-src && echo -n "  비밀 파일 수(0 이어야 함): "; find . -name "*.tfvars" -o -name "*.tfstate*" | wc -l'

echo "== [2/3] Checkov 준비"
ssh ubuntu@"$K6" 'dpkg -s python3-venv >/dev/null 2>&1 || sudo DEBIAN_FRONTEND=noninteractive apt-get install -y -qq python3-venv >/dev/null 2>&1
  [ -x ~/checkov-venv/bin/checkov ] || { python3 -m venv ~/checkov-venv && ~/checkov-venv/bin/pip install -q checkov; }
  echo -n "  checkov "; ~/checkov-venv/bin/checkov --version'

echo "== [3/3] 검사"
ssh ubuntu@"$K6" 'cd ~/checkov-src && ~/checkov-venv/bin/checkov -d terraform --framework terraform secrets --compact' > "$OUT.txt" 2>&1 || true
ssh ubuntu@"$K6" 'cd ~/checkov-src && ~/checkov-venv/bin/checkov -d terraform --framework terraform secrets -o json --quiet 2>/dev/null' > "$OUT.json" || true
py - "$OUT.json" <<'PY'
import json, sys
raw = open(sys.argv[1], encoding="utf-8").read().strip()
d = json.loads(raw) if raw else {}
for r in (d if isinstance(d, list) else [d]):
    s = r.get("summary", r)
    print(f"  [{r.get('check_type', '전체')}] 읽은 자원 {s.get('resource_count', '-')}개, 통과 {s.get('passed', 0)}, 실패 {s.get('failed', 0)}, "
          f"건너뜀 {s.get('skipped', 0)}, 읽기 오류 {s.get('parsing_errors', 0)}")
    for c in r.get("results", {}).get("failed_checks", []):
        print(f"    FAILED {c['check_id']} {c['resource']} ({c['file_path']}) - {c.get('check_name', '')}")
PY
echo "  전체 결과: ${OUT#$ROOT/}.txt / .json"
