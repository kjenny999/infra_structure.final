#!/usr/bin/env bash
# 보호 목록 DB 복제 설정: db-1(주) → db-2(복제)
# 사용법: 저장소 어디서든  scripts/setup-replication.sh
# 필요: VPN 연결, 환경변수 REPL_PASSWORD (~/.leakguard.env)
set -euo pipefail
cd "$(dirname "$0")/../terraform"
: "${REPL_PASSWORD:?REPL_PASSWORD 가 없어요. source ~/.leakguard.env 를 먼저 하세요}"

DB1=$(terraform output -raw db_primary_ip)
DB2=$(terraform output -raw db_replica_ip)
CONF=../config/mysql
echo "db-1: $DB1 / db-2: $DB2"

echo "[1/4] 설정 파일 보내고 MariaDB 재시작"
ssh ubuntu@"$DB1" 'sudo tee /etc/mysql/mariadb.conf.d/60-repl.cnf >/dev/null' < "$CONF/60-repl-primary.cnf"
ssh ubuntu@"$DB2" 'sudo tee /etc/mysql/mariadb.conf.d/60-repl.cnf >/dev/null' < "$CONF/60-repl-replica.cnf"
ssh ubuntu@"$DB1" 'sudo systemctl restart mariadb'
ssh ubuntu@"$DB2" 'sudo systemctl restart mariadb'

echo "[2/4] db-1 에 복제용 출입증(repl 계정) 만들기"
ssh ubuntu@"$DB1" "sudo mariadb -e \"CREATE USER IF NOT EXISTS 'repl'@'%' IDENTIFIED BY '${REPL_PASSWORD}'; ALTER USER 'repl'@'%' IDENTIFIED BY '${REPL_PASSWORD}'; GRANT REPLICATION SLAVE ON *.* TO 'repl'@'%'; FLUSH PRIVILEGES;\""

echo "[3/4] db-2 를 db-1 에 연결"
ssh ubuntu@"$DB2" "sudo mariadb -e \"STOP SLAVE; CHANGE MASTER TO MASTER_HOST='${DB1}', MASTER_USER='repl', MASTER_PASSWORD='${REPL_PASSWORD}', MASTER_USE_GTID=slave_pos; START SLAVE;\""
sleep 3

echo "[4/4] 연결 상태"
ssh ubuntu@"$DB2" "sudo mariadb -e 'SHOW SLAVE STATUS\G'" \
  | grep -E "Slave_IO_Running|Slave_SQL_Running|Seconds_Behind_Master|Last_IO_Error"
