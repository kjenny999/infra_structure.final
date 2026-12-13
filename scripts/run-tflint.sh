#!/usr/bin/env bash
# Terraform 코드 규칙 검사 (TFLint, terraform 기본 규칙). k6 서버에서 실행.
# run-checkov.sh 가 보낸 ~/checkov-src 를 쓰므로, 코드를 고쳤으면 checkov 를 먼저 다시 실행한다.
# 사용법: scripts/run-tflint.sh <이름>   → evidence/static-analysis/tflint-<이름>.txt
set -euo pipefail
ROOT=$(cd "$(dirname "$0")/.." && pwd)
K6=$(terraform -chdir="$ROOT/terraform/sandbox" output -raw k6_ip)
OUT="$ROOT/evidence/static-analysis/tflint-${1:-run}.txt"
ssh ubuntu@"$K6" 'command -v tflint >/dev/null || {
    command -v unzip >/dev/null || sudo DEBIAN_FRONTEND=noninteractive apt-get install -y -qq unzip >/dev/null 2>&1
    curl -fsSL -o /tmp/tflint.zip https://github.com/terraform-linters/tflint/releases/download/v0.55.1/tflint_linux_amd64.zip
    sudo unzip -o -q /tmp/tflint.zip -d /usr/local/bin; }
  echo -n "  "; tflint --version | head -1'
ssh ubuntu@"$K6" 'cd ~/checkov-src/terraform && printf "plugin \"terraform\" {\n  enabled = true\n  preset  = \"all\"\n}\n" > .tflint.hcl && tflint --recursive --config "$PWD/.tflint.hcl" -f compact' > "$OUT" 2>&1 || true
echo -n "  걸린 항목: "; grep -cE '(Warning|Error|Notice) - ' "$OUT" || true
grep -E '(Warning|Error|Notice) - ' "$OUT" | sed 's/^/  /' | head -30
echo "  전체 결과: ${OUT#$ROOT/}"
