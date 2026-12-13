#!/usr/bin/env bash
# 6단계 준비: 부하 발생기(k6) 설치, Prometheus 가 k6 기록을 받게 설정
set -euo pipefail
ROOT=$(cd "$(dirname "$0")/.." && pwd)
K6=$(terraform -chdir="$ROOT/terraform/sandbox" output -raw k6_ip)
MON=$(terraform -chdir="$ROOT/terraform" output -raw mon_ip)

echo "== [1/2] k6 설치: $K6"
ssh ubuntu@"$K6" 'set -e
  if ! command -v k6 >/dev/null; then
    VER=$(curl -fsSI https://github.com/grafana/k6/releases/latest | tr -d "\r" | sed -nE "s#^location: .*/tag/(v[0-9.]+)\$#\1#Ip")
    echo "  버전: $VER"
    curl -fsSL "https://github.com/grafana/k6/releases/download/$VER/k6-$VER-linux-amd64.tar.gz" \
      | sudo tar -xz -C /usr/local/bin --strip-components=1 "k6-$VER-linux-amd64/k6"
  fi
  k6 version'

echo "== [2/2] Prometheus: remote write 수신 + native histogram"
ssh ubuntu@"$MON" 'set -e
  F=/etc/default/prometheus
  if ! sudo grep -q "enable-remote-write-receiver" $F; then
    if sudo grep -q "^ARGS=" $F; then
      sudo sed -i "s|^ARGS=\"|ARGS=\"--web.enable-remote-write-receiver --enable-feature=native-histograms |" $F
    else
      echo "ARGS=\"--web.enable-remote-write-receiver --enable-feature=native-histograms\"" | sudo tee -a $F >/dev/null
    fi
    sudo systemctl restart prometheus
  fi
  sleep 2
  echo -n "  prometheus: "; systemctl is-active prometheus
  sudo grep "^ARGS=" $F'
