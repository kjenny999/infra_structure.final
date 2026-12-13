#!/usr/bin/env bash
# 장부 복원: db-2 의 백업 파일을 db-1(원본)에 복원한다. 복제로 db-2 도 같이 맞춰진다.
# 사용법: scripts/restore.sh [백업파일경로]   (생략하면 가장 최근 백업)
set -euo pipefail
cd "$(dirname "$0")/../terraform"
DB1=$(terraform output -raw db_primary_ip)
DB2=$(terraform output -raw db_replica_ip)
W=$(terraform output -raw worker_ip)
F="${1:-$(ssh ubuntu@"$DB2" "sudo sh -c 'ls -1t /var/backups/leakguard/leakguard-*.sql.gz 2>/dev/null | head -1'")}"
[ -n "$F" ] || { echo "❌ 백업 파일을 찾지 못함. scripts/backup.sh 를 먼저 실행하세요"; exit 1; }
echo "== 복원할 백업: $F"

start=$(date +%s)
echo "  [1/4] 청소 직원 잠시 정지 (복원 중 빈 표를 읽지 않게)"
ssh ubuntu@"$W" 'sudo systemctl stop lg-worker'
echo "  [2/4] db-2 → db-1 로 백업 흘려보내 복원"
ssh ubuntu@"$DB2" "sudo cat '$F'" | ssh ubuntu@"$DB1" 'gunzip | sudo mariadb'
echo "  [3/4] 확인 (db-1, db-2)"
for h in "$DB1" "$DB2"; do
  ssh ubuntu@"$h" "sudo mariadb leakguard -N -e \"SELECT CONCAT('  ', @@hostname, ': 보호 목록 ', (SELECT COUNT(*) FROM protected), '개, 자원 ', (SELECT COUNT(*) FROM resources), '개')\""
done
echo "  [4/4] 청소 직원 다시 시작"
ssh ubuntu@"$W" 'sudo systemctl start lg-worker'
echo "  복원 걸린 시간: $(( $(date +%s) - start ))초"
