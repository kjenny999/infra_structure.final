#!/usr/bin/env bash
# 표준 입력으로 받은 비밀 내용을 서버 파일 하나에 root 600 으로 넣는다 (7주차 D).
# Terraform(tfstate)과 저장소를 거치지 않는다.
# 사용법: printf 'KEY=value\n' | scripts/put-secret.sh <서버IP> <원격경로>
set -euo pipefail
host="$1"; path="$2"
ssh ubuntu@"$host" "sudo mkdir -p \$(dirname '$path') && sudo tee '$path' >/dev/null && sudo chown root:root '$path' && sudo chmod 600 '$path'"
echo "  비밀 넣음: $host:$path (root 600)"
