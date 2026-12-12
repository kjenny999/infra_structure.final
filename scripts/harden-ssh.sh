#!/usr/bin/env bash
# SSH 비밀번호 접속 끄기, 키로만 접속 (7주차)
# 01- 로 시작하는 파일명이어야 cloud-init 이 만든 50-cloud-init.conf 보다 먼저 읽혀서 이긴다.
set -euo pipefail
cd "$(dirname "$0")/../terraform"
IPRE='[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+'
HOSTS=$( { terraform output -json; (cd sandbox && terraform output -json 2>/dev/null) || true; } | grep -oE "$IPRE" | sort -u)

for h in $HOSTS; do
  echo -n "$h: "
  ssh ubuntu@"$h" "printf 'PasswordAuthentication no\nKbdInteractiveAuthentication no\n' | sudo tee /etc/ssh/sshd_config.d/01-leakguard.conf >/dev/null \
    && sudo sshd -t && sudo systemctl restart ssh \
    && sudo sshd -T | grep -i '^passwordauthentication'"
done
