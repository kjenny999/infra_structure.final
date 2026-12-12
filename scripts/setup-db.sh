#!/usr/bin/env bash
# 장부(leakguard DB) 꾸미기: 스키마, 최소 권한 계정, 모의 자원 4,000건, 보호 목록(before: app-2 누락)
# 사용법: 저장소 어디서든  scripts/setup-db.sh
# 필요: VPN, ~/.leakguard.env (APP_DB_PASSWORD, WORKER_DB_PASSWORD). db-1 에 쓰면 db-2 로 복제된다.
set -euo pipefail
cd "$(dirname "$0")/../terraform"
: "${APP_DB_PASSWORD:?source ~/.leakguard.env 를 먼저 하세요}"
: "${WORKER_DB_PASSWORD:?source ~/.leakguard.env 를 먼저 하세요}"

DB1=$(terraform output -raw db_primary_ip)
DB2=$(terraform output -raw db_replica_ip)
NAMES=$(terraform output -json infra_vm_names | grep -oE 'lg-[a-z0-9-]+')
PROTECT=$(echo "$NAMES" | grep -E '^lg-(lb-1|app-1|db-1|db-2)-' || true)

echo "[1/4] 장부 칸 나누기 (schema.sql)"
ssh ubuntu@"$DB1" 'sudo mariadb' < ../config/mysql/schema.sql

echo "[2/4] 출입증: lg_app(읽기만), lg_worker(보호 목록은 읽기만)"
ssh ubuntu@"$DB1" "sudo mariadb -e \"
  CREATE USER IF NOT EXISTS 'lg_app'@'10.0.%' IDENTIFIED BY '${APP_DB_PASSWORD}';
  ALTER USER 'lg_app'@'10.0.%' IDENTIFIED BY '${APP_DB_PASSWORD}';
  GRANT SELECT ON leakguard.* TO 'lg_app'@'10.0.%';
  CREATE USER IF NOT EXISTS 'lg_worker'@'10.0.%' IDENTIFIED BY '${WORKER_DB_PASSWORD}';
  ALTER USER 'lg_worker'@'10.0.%' IDENTIFIED BY '${WORKER_DB_PASSWORD}';
  GRANT SELECT ON leakguard.* TO 'lg_worker'@'10.0.%';
  GRANT INSERT, UPDATE, DELETE ON leakguard.resources TO 'lg_worker'@'10.0.%';
  GRANT INSERT ON leakguard.actions TO 'lg_worker'@'10.0.%';
  GRANT INSERT ON leakguard.audit_log TO 'lg_worker'@'10.0.%';
  FLUSH PRIVILEGES;\""

echo "[3/4] 모의 자원 4,000건 (seed.sql)"
ssh ubuntu@"$DB1" 'sudo mariadb' < ../config/mysql/seed.sql

echo "[4/4] 보호 목록 (before: lg-app-2 는 일부러 누락 = 사람의 실수 연출)"
VALUES=$(for n in $PROTECT; do printf "('%s','shared-infra','platform-team')," "$n"; done | sed 's/,$//')
ssh ubuntu@"$DB1" "sudo mariadb leakguard -e \"DELETE FROM protected; INSERT INTO protected (name, reason, added_by) VALUES ${VALUES};\""

sleep 2
echo "== db-2 (복제본) 에서 확인 =="
ssh ubuntu@"$DB2" "sudo mariadb leakguard -e \"
  SELECT kind, COUNT(*) AS total, SUM(owner IS NULL) AS orphan FROM resources WHERE source='mock' GROUP BY kind;
  SELECT name FROM protected ORDER BY name;\""
