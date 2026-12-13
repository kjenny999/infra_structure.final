#!/usr/bin/env bash
# Terraform plan 을 Conftest 정책(terraform/policy)으로 검사한다. 루트와 sandbox 둘 다.
# plan 파일(tfplan, plan.json)에는 변수 값이 들어갈 수 있으므로 검사 후 바로 지운다.
# 사용법: scripts/policy-check.sh <이름>   → evidence/policy/<이름>-<root|sandbox>.txt
set -uo pipefail
ROOT=$(cd "$(dirname "$0")/.." && pwd)
export PATH="$HOME/bin:$PATH"
: "${TF_VAR_api_key:?source ~/.leakguard.env 를 먼저 하세요}"
mkdir -p "$ROOT/evidence/policy"
rc=0
for d in terraform terraform/sandbox; do
  tag=$([ "$d" = terraform ] && echo root || echo sandbox)
  out="$ROOT/evidence/policy/${1:-run}-$tag.txt"
  echo "== $d"
  ( cd "$ROOT/$d" && terraform plan -out=tfplan -input=false >/dev/null && terraform show -json tfplan > plan.json ) \
    || { echo "  plan 실패"; rc=1; continue; }
  conftest test "$ROOT/$d/plan.json" -p "$ROOT/terraform/policy" --no-color > "$out" 2>&1 || rc=1
  rm -f "$ROOT/$d/tfplan" "$ROOT/$d/plan.json"
  sed 's/^/  /' "$out"
done
echo "  계획서 파일 삭제됨: $(ls "$ROOT"/terraform/plan.json "$ROOT"/terraform/sandbox/plan.json 2>/dev/null | wc -l)개 남음 (0 이어야 함)"
exit $rc
