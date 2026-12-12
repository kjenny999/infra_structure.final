#!/usr/bin/env bash
# 보호 목록 DB VIP 설정: db-1(MASTER) / db-2(BACKUP) + app·worker 길 안내
# 사용법: 저장소 어디서든  scripts/setup-vip.sh
# 필요: VPN 연결, 환경변수 KEEPALIVED_PASS (~/.leakguard.env)
set -euo pipefail
cd "$(dirname "$0")/../terraform"
: "${KEEPALIVED_PASS:?KEEPALIVED_PASS 가 없어요. source ~/.leakguard.env 를 먼저 하세요}"

VIP=192.168.77.10
CONF=../config/keepalived
DB1=$(terraform output -raw db_primary_ip)
DB2=$(terraform output -raw db_replica_ip)
WORKER=$(terraform output -raw worker_ip)
APPS=$(terraform output -json app_ips | grep -oE '[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+')

iface() { ssh ubuntu@"$1" "ip -o -4 route show to default | awk '{print \$5}'"; }

render_ka() { # STATE PRIORITY IFACE SRC PEER
  sed -e "s/{{STATE}}/$1/" -e "s/{{PRIORITY}}/$2/" -e "s/{{IFACE}}/$3/g" \
      -e "s/{{SRC_IP}}/$4/" -e "s/{{PEER_IP}}/$5/" -e "s/{{VIP}}/$VIP/" \
      -e "s/{{AUTH_PASS}}/$KEEPALIVED_PASS/" "$CONF/keepalived.conf.tmpl"
}

echo "[1/3] db-1(MASTER), db-2(BACKUP) 에 Keepalived 설정"
I1=$(iface "$DB1"); I2=$(iface "$DB2")
render_ka MASTER 110 "$I1" "$DB1" "$DB2" | ssh ubuntu@"$DB1" 'sudo tee /etc/keepalived/keepalived.conf >/dev/null'
render_ka BACKUP 100 "$I2" "$DB2" "$DB1" | ssh ubuntu@"$DB2" 'sudo tee /etc/keepalived/keepalived.conf >/dev/null'
for h in "$DB1" "$DB2"; do
  ssh ubuntu@"$h" 'sudo systemctl enable keepalived >/dev/null 2>&1; sudo systemctl restart keepalived'
done

echo "[2/3] app, worker 에 VIP 길 안내 서비스 등록"
for h in $APPS "$WORKER"; do
  I=$(iface "$h")
  sed -e "s/{{VIP}}/$VIP/g" -e "s/{{IFACE}}/$I/" "$CONF/lg-vip-route.service.tmpl" \
    | ssh ubuntu@"$h" 'sudo tee /etc/systemd/system/lg-vip-route.service >/dev/null && sudo systemctl daemon-reload && sudo systemctl enable --now lg-vip-route.service >/dev/null 2>&1 && sudo systemctl restart lg-vip-route.service'
done

sleep 5
echo "[3/3] 상태"
echo -n "db-1: "; ssh ubuntu@"$DB1" "ip -br a | grep -q $VIP && echo '문패 있음 (MASTER)' || echo '문패 없음'"
echo -n "db-2: "; ssh ubuntu@"$DB2" "ip -br a | grep -q $VIP && echo '문패 있음' || echo '문패 없음 (BACKUP 대기)'"
echo -n "worker → VIP 3306: "; ssh ubuntu@"$WORKER" "nc -z -w 2 $VIP 3306 && echo 열림 || echo 닫힘"
