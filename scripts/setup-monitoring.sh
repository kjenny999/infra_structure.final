#!/usr/bin/env bash
# CCTV 관제실(mon-1): Prometheus 수집 대상·알림 규칙 배포, Alertmanager·Grafana 설치 (6주차)
# 사용법: 저장소 어디서든  scripts/setup-monitoring.sh
set -euo pipefail
cd "$(dirname "$0")/../terraform"
IPRE='[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+'

MON=$(terraform output -json mon_ip | grep -oE "$IPRE" || true)
if [ -z "$MON" ]; then echo "mon-1 이 없어요 (enable_max = false ?)"; exit 1; fi
LB=$(terraform output -raw lb_ip)
APPS=$(terraform output -json app_ips | grep -oE "$IPRE")
DB1=$(terraform output -raw db_primary_ip)
DB2=$(terraform output -raw db_replica_ip)
WORKER=$(terraform output -raw worker_ip)
BROKER=$(terraform output -raw broker_ip)
ATT=$(cd sandbox && terraform output -json attacker_ip 2>/dev/null | grep -oE "$IPRE" || true)
K6=$(cd sandbox && terraform output -json k6_ip 2>/dev/null | grep -oE "$IPRE" || true)
echo "mon-1: $MON"

target() { printf "      - targets: ['%s:9100']\n        labels:\n          name: '%s'\n" "$1" "$2"; }

echo "[1/4] Prometheus 설정 만들기"
TMP=$(mktemp)
{
  cat <<YAML
global:
  scrape_interval: 15s
  evaluation_interval: 15s

alerting:
  alertmanagers:
    - static_configs:
        - targets: ['localhost:9093']

rule_files:
  - /etc/prometheus/alerts.yml

scrape_configs:
  - job_name: node
    static_configs:
YAML
  target "$LB" lg-lb-1
  i=1; for h in $APPS; do target "$h" "lg-app-$i"; i=$((i+1)); done
  target "$DB1" lg-db-1
  target "$DB2" lg-db-2
  target "$WORKER" lg-worker-1
  target "$BROKER" lg-broker-1
  target localhost lg-mon-1
  if [ -n "$ATT" ]; then target "$ATT" lg-attacker-1; fi
  if [ -n "$K6" ]; then target "$K6" lg-k6-1; fi
  echo "  - job_name: api"
  echo "    static_configs:"
  i=1; for h in $APPS; do
    printf "      - targets: ['%s:8000']\n        labels:\n          name: '%s'\n" "$h" "lg-app-$i"; i=$((i+1))
  done
  echo "  - job_name: broker"
  echo "    static_configs:"
  printf "      - targets: ['%s:9000']\n        labels:\n          name: 'lg-broker-1'\n" "$BROKER"
} > "$TMP"

echo "[2/4] mon-1 에 보내기"
ssh ubuntu@"$MON" 'sudo tee /etc/prometheus/prometheus.yml >/dev/null' < "$TMP"
ssh ubuntu@"$MON" 'sudo tee /etc/prometheus/alerts.yml >/dev/null' < ../config/prometheus/alerts.yml
rm -f "$TMP"

echo "[3/4] 문법 검사 후 Prometheus 재시작"
ssh ubuntu@"$MON" 'promtool check config /etc/prometheus/prometheus.yml && sudo systemctl restart prometheus'

echo "[4/4] Alertmanager·Grafana 설치 확인 (처음이면 2~4분)"
ssh ubuntu@"$MON" 'bash -s' <<'REMOTE'
set -e
export DEBIAN_FRONTEND=noninteractive
if ! dpkg -s prometheus-alertmanager >/dev/null 2>&1; then
  sudo apt-get update -qq && sudo apt-get install -y -qq prometheus-alertmanager >/dev/null
fi
sudo systemctl enable --now prometheus-alertmanager >/dev/null 2>&1 || true

if ! dpkg -s grafana >/dev/null 2>&1; then
  sudo apt-get install -y -qq apt-transport-https wget gpg >/dev/null
  sudo mkdir -p /etc/apt/keyrings
  wget -q -O - https://apt.grafana.com/gpg.key | gpg --dearmor | sudo tee /etc/apt/keyrings/grafana.gpg >/dev/null
  echo "deb [signed-by=/etc/apt/keyrings/grafana.gpg] https://apt.grafana.com stable main" | sudo tee /etc/apt/sources.list.d/grafana.list >/dev/null
  sudo apt-get update -qq && sudo apt-get install -y -qq grafana >/dev/null
fi
sudo systemctl enable --now grafana-server >/dev/null 2>&1
echo "prometheus: $(systemctl is-active prometheus) / alertmanager: $(systemctl is-active prometheus-alertmanager) / grafana: $(systemctl is-active grafana-server)"
REMOTE

sleep 20
echo "수집 대상 상태:"
ssh ubuntu@"$MON" "curl -s localhost:9090/api/v1/targets | grep -oE '\"health\":\"[a-z]+\"' | sort | uniq -c"
echo "화면: http://$MON:3000 (Grafana)  /  http://$MON:9090 (Prometheus)"
