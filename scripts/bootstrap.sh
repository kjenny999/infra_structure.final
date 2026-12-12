#!/usr/bin/env bash
# 다시 지은 뒤 원래 상태로 한 번에: terraform apply 다음에 실행한다.
# 필요: VPN 연결, ~/.leakguard.env (REPL_PASSWORD, KEEPALIVED_PASS)
set -euo pipefail
cd "$(dirname "$0")"
SECONDS=0
: "${REPL_PASSWORD:?source ~/.leakguard.env 를 먼저 하세요}"
: "${KEEPALIVED_PASS:?source ~/.leakguard.env 를 먼저 하세요}"
: "${APP_DB_PASSWORD:?source ~/.leakguard.env 를 먼저 하세요}"
: "${WORKER_DB_PASSWORD:?source ~/.leakguard.env 를 먼저 하세요}"
: "${WORKER_CLIENT_SECRET:?source ~/.leakguard.env 를 먼저 하세요}"
IPRE='[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+'
ALL=$( { (cd ../terraform && terraform output -json); (cd ../terraform/sandbox && terraform output -json 2>/dev/null) || true; } | grep -oE "$IPRE" | sort -u)

echo "[0/6] 옛 SSH 지문 지우고 cloud-init 끝날 때까지 기다리기"
for h in $ALL; do ssh-keygen -R "$h" >/dev/null 2>&1 || true; done
for h in $ALL; do
  echo -n "  $h ... "
  for try in 1 2 3 4 5 6 7 8 9 10; do
    ssh -o ConnectTimeout=5 ubuntu@"$h" 'cloud-init status --wait >/dev/null; echo 준비됨' 2>/dev/null && break
    sleep 15
  done
done

echo "[1/6] DB 복제";            ./setup-replication.sh
echo "[1+/6] 장부 꾸미기";        ./setup-db.sh
echo "[2/6] DB VIP";             ./setup-vip.sh
echo "[3/6] 창구 배치";         ./deploy-api.sh
echo "[3a/6] 경비실 배치";       ./deploy-broker.sh
echo "[3b/6] 청소 직원 배치";    ./deploy-worker.sh after
echo "[3+/6] 정문 Nginx";       ./setup-lb.sh on
echo "[4/6] CCTV";               ./setup-monitoring.sh
echo "[5/6] SSH 비밀번호 끄기";  ./harden-ssh.sh
echo "[6/6] 방화벽 (마지막)";    ./setup-firewall.sh

echo "원상복구 끝: ${SECONDS}초"
