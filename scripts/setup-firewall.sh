#!/usr/bin/env bash
# 서버별 ufw 문 단속 (2주차 ufw, 7주차 A 경계 최소 개방)
# 사용법: 저장소 어디서든  scripts/setup-firewall.sh
# 원칙: 기본은 전부 막고, 표에 적힌 사람에게 필요한 문만 연다. SSH 허용을 먼저 넣고 켠다.
set -euo pipefail
cd "$(dirname "$0")/../terraform"
IPRE='[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+'

LB=$(terraform output -raw lb_ip)
APPS=$(terraform output -json app_ips | grep -oE "$IPRE")
DB1=$(terraform output -raw db_primary_ip)
DB2=$(terraform output -raw db_replica_ip)
WORKER=$(terraform output -raw worker_ip)
BROKER=$(terraform output -raw broker_ip)
MON=$(terraform output -json mon_ip | grep -oE "$IPRE" || true)
SANDBOX=$(cd sandbox && terraform output -json 2>/dev/null | grep -oE "$IPRE" || true)

# 서버가 보는 내 PC 주소 → 그 /24 대역을 관리자 대역으로
MYIP=$(ssh ubuntu@"$LB" 'echo $SSH_CLIENT' | awk '{print $1}')
ADMIN_NET=$(echo "$MYIP" | awk -F. '{print $1"."$2"."$3".0/24"}')
echo "내 PC 주소: $MYIP → SSH·관리 화면 허용 대역: $ADMIN_NET"

# 규칙 조각 만들기
tcp()  { echo "&& sudo ufw allow from $1 to any port $2 proto tcp >/dev/null"; }   # 특정 사람에게 특정 문
anyp() { echo "&& sudo ufw allow from $1 >/dev/null"; }                            # 특정 사람에게 모든 문
open() { echo "&& sudo ufw allow $1/tcp >/dev/null"; }                             # 누구에게나 이 문
mon9100() { [ -n "$MON" ] && tcp "$MON" 9100 || true; }

apply() { # 호스트이름표 IP 규칙...
  name=$1; host=$2; shift 2
  echo "== $name ($host)"
  ssh ubuntu@"$host" "sudo ufw --force reset >/dev/null \
    && sudo ufw default deny incoming >/dev/null \
    && sudo ufw default allow outgoing >/dev/null \
    && sudo ufw allow from $ADMIN_NET to any port 22 proto tcp >/dev/null \
    $* \
    && sudo ufw --force enable >/dev/null \
    && sudo ufw status | sed -n '1p'"
}

# lb: 공개 정문
apply lb "$LB" "$(open 80) $(open 443) $(mon9100)"

# app: lb 와 mon 에게만 8000
for h in $APPS; do
  R="$(tcp "$LB" 8000) $(mon9100)"
  [ -n "$MON" ] && R="$R $(tcp "$MON" 8000)"
  apply app "$h" "$R"
done

# db: 서로는 전부, app·worker 에게 3306
DBR=""
for h in $APPS "$WORKER"; do DBR="$DBR $(tcp "$h" 3306)"; done
apply db-1 "$DB1" "$(anyp "$DB2") $DBR $(mon9100)"
apply db-2 "$DB2" "$(anyp "$DB1") $DBR $(mon9100)"

# worker: 들어올 일 없음 (SSH, 체온계만)
apply worker "$WORKER" "$(mon9100)"

# broker: worker 에게만 9000 (S4 개선의 핵심)
apply broker "$BROKER" "$(tcp "$WORKER" 9000) $(mon9100) $([ -n "$MON" ] && tcp "$MON" 9000)"

# mon: 내 PC 에게만 Prometheus·Grafana 화면
[ -n "$MON" ] && apply mon "$MON" "$(tcp "$ADMIN_NET" 9090) $(tcp "$ADMIN_NET" 3000)"

# 놀이터: SSH 만
for h in $SANDBOX; do apply sandbox "$h" "$(mon9100)"; done

echo "완료"

# --- 6단계: 부하 발생기(k6) → 정문 lb:80, CCTV mon:9090 (k6 기록 보내기)
# 위의 apply 가 규칙을 새로 쓰므로 맨 끝에 덧붙인다
ROOT_K6=$(git rev-parse --show-toplevel)
K6_IP=$(terraform -chdir="$ROOT_K6/terraform/sandbox" output -raw k6_ip 2>/dev/null || true)
if [ -n "$K6_IP" ]; then
  LB_IP=$(terraform -chdir="$ROOT_K6/terraform" output -raw lb_ip)
  MON_IP=$(terraform -chdir="$ROOT_K6/terraform" output -raw mon_ip 2>/dev/null || true)
  ssh ubuntu@"$LB_IP" "sudo ufw allow proto tcp from $K6_IP to any port 80 >/dev/null"
  [ -n "$MON_IP" ] && ssh ubuntu@"$MON_IP" "sudo ufw allow proto tcp from $K6_IP to any port 9090 >/dev/null"
  echo "  k6 → lb:80, mon:9090 허용"
fi
