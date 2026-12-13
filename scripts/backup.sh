#!/usr/bin/env bash
# 장부 백업: db-2(복제본)에 백업 프로그램 + 15분 cron 설치, 그리고 지금 한 번 실행.
# 백업 파일: db-2 의 /var/backups/leakguard/leakguard-<UTC시각>.sql.gz (하루치 96개 보관)
set -euo pipefail
cd "$(dirname "$0")/../terraform"
DB2=$(terraform output -raw db_replica_ip)
echo "== 백업 서버: db-2 $DB2"

ssh ubuntu@"$DB2" 'sudo tee /usr/local/sbin/lg-backup.sh >/dev/null && sudo chmod 750 /usr/local/sbin/lg-backup.sh' <<'SH'
#!/usr/bin/env bash
set -euo pipefail
D=/var/backups/leakguard; mkdir -p "$D"; chmod 700 "$D"
F="$D/leakguard-$(date -u +%Y%m%dT%H%M%SZ).sql.gz"
mariadb-dump --single-transaction --routines --databases leakguard | gzip > "$F.tmp" && mv "$F.tmp" "$F"
ls -1t "$D"/leakguard-*.sql.gz | tail -n +97 | xargs -r rm -f
echo "$F"
SH

echo '*/15 * * * * root /usr/local/sbin/lg-backup.sh >/dev/null 2>&1' | ssh ubuntu@"$DB2" 'sudo tee /etc/cron.d/leakguard-backup >/dev/null'
echo "  15분 예약: $(ssh ubuntu@"$DB2" 'cat /etc/cron.d/leakguard-backup')"

F=$(ssh ubuntu@"$DB2" 'sudo /usr/local/sbin/lg-backup.sh')
echo "  지금 백업: $F ($(ssh ubuntu@"$DB2" "sudo du -h $F | cut -f1"))"
echo "  찍은 시각: $(date '+%F %T') KST"
