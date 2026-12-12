#!/usr/bin/env bash
# 정문 Nginx 설정: app 서버로 분산 + 헬스체크 + proxy_cache
# 사용법: scripts/setup-lb.sh        (캐시 켬, 기본)
#         scripts/setup-lb.sh off    (캐시 끔, 6단계 비교용)
#         scripts/setup-lb.sh on placeholder  (app 에 임시 직원도 세움, 4단계용)
set -euo pipefail
CACHE="${1:-on}"
PLACEHOLDER="${2:-}"
cd "$(dirname "$0")/../terraform"

LB=$(terraform output -raw lb_ip)
APPS=$(terraform output -json app_ips | grep -oE '[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+')
echo "lb: $LB / app: $(echo $APPS)"

if [ "$PLACEHOLDER" = "placeholder" ]; then
  echo "[1/4] app 서버에 임시 직원(:8000) 세우기"
  for h in $APPS; do
    ssh ubuntu@"$h" "sudo mkdir -p /opt/lg-placeholder/api/teams && \
      echo \"ok\" | sudo tee /opt/lg-placeholder/healthz >/dev/null && \
      echo \"{\\\"served_by\\\": \\\"\$(hostname)\\\"}\" | sudo tee /opt/lg-placeholder/api/teams/cost >/dev/null && \
      echo \"<h1>LeakGuard placeholder: \$(hostname)</h1>\" | sudo tee /opt/lg-placeholder/index.html >/dev/null"
    ssh ubuntu@"$h" 'sudo tee /etc/systemd/system/lg-placeholder.service >/dev/null' < ../config/app/lg-placeholder.service
    ssh ubuntu@"$h" 'sudo systemctl daemon-reload && sudo systemctl enable --now lg-placeholder >/dev/null 2>&1 && sudo systemctl restart lg-placeholder'
  done
else
  echo "[1/4] 임시 직원 단계 건너뜀"
fi

echo "[2/4] 설정 만들기 (캐시: $CACHE)"
UPSTREAMS=""
for h in $APPS; do
  UPSTREAMS="${UPSTREAMS}    server ${h}:8000 max_fails=2 fail_timeout=5s;\n"
done
if [ "$CACHE" = "on" ]; then
  CACHE_BLOCK='        proxy_cache api_cache;\n        proxy_cache_valid 200 10s;\n        proxy_cache_lock on;\n        add_header X-Cache-Status $upstream_cache_status always;'
else
  CACHE_BLOCK='        # 캐시 꺼짐 (6단계 비교용)\n        add_header X-Cache-Status OFF always;'
fi
CONF=$(sed -e "s|{{UPSTREAM_SERVERS}}|${UPSTREAMS}|" -e "s|{{CACHE_BLOCK}}|${CACHE_BLOCK}|" ../config/nginx/lb.conf.tmpl)

echo "[3/4] lb 에 보내기 (기본 첫 화면은 끔)"
printf '%b\n' "$CONF" | ssh ubuntu@"$LB" 'sudo tee /etc/nginx/conf.d/lb.conf >/dev/null'
ssh ubuntu@"$LB" 'sudo rm -f /etc/nginx/sites-enabled/default && sudo mkdir -p /var/cache/nginx/api_cache && sudo chown www-data:www-data /var/cache/nginx/api_cache'

echo "[4/4] 문법 검사 후 적용"
ssh ubuntu@"$LB" 'sudo nginx -t && sudo systemctl reload nginx'
echo "완료: http://$LB/"
