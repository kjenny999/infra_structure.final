# infra_structure.final
# LeakGuard

여러 팀이 함께 쓰는 클라우드 계정에서 방치된 자원을 찾아 정리하는 FinOps 서비스.
정리 권한이 사고가 되지 않도록 보안(1순위)과 가용성(2순위)을 지키는 인프라를 Terraform으로 구축한다.

> 구성도, 주요 수치, 실행 방법은 과제 마무리 단계에서 채운다.

## 다시 짓는 법 (재현)

준비: VPN 연결, 저장소 밖 `~/.leakguard.env` 에 `TF_VAR_api_key`, `TF_VAR_secret_key`, `REPL_PASSWORD`, `KEEPALIVED_PASS` (값은 저장소에 없음)

```bash
source ~/.leakguard.env
cp terraform/terraform.tfvars.example terraform/terraform.tfvars   # 학번, 네트워크 ID, 공개키 입력
cd terraform && terraform init && terraform apply                  # 본 단지 8대
cd sandbox && terraform init && terraform apply && cd ../..         # 놀이터 (attacker, k6, 미끼 디스크)
scripts/bootstrap.sh                                                # 복제 → VIP → Nginx → 모니터링 → SSH 잠금 → 방화벽
```

| 스크립트 | 하는 일 |
| --- | --- |
| `scripts/setup-replication.sh` | MariaDB 주(db-1) → 복제(db-2) |
| `scripts/setup-db.sh` | 장부: 스키마, 최소 권한 DB 계정, 모의 자원 4,000건, 보호 목록(before) |
| `scripts/setup-vip.sh` | Keepalived VIP 192.168.77.10 (유니캐스트, MariaDB 상태 감시) |
| `scripts/deploy-api.sh` | 대시보드 API(Flask+gunicorn) 배치, 비밀은 /etc/leakguard/api.env (root 600) |
| `scripts/deploy-broker.sh` | 열쇠 경비실: 클라우드 키는 broker 에만, 허용 목록·토큰 15분·감사 로그 |
| `scripts/deploy-worker.sh [after\|before]` | 청소 직원: after(기본)=broker 경유·fail-closed·차단기, before=시나리오 재현용 |
| `scripts/put-secret.sh` | 비밀을 서버 파일 하나에 root 600 으로 (Terraform·저장소 미경유) |
| `scripts/setup-k6.sh` | 부하 발생기 k6 설치, Prometheus remote write 수신 켜기 |
| `scripts/run-k6.sh <smoke\|baseline\|step\|steady> <이름>` | 부하 시험 실행, 결과를 evidence/perf/ 로 |
| `scripts/backup.sh` | 장부 백업: db-2 에 15분 cron 설치 + 지금 한 번 (하루치 보관) |
| `scripts/restore.sh [파일]` | 장부 복원: 최근 백업을 db-1 에 복원 (복제로 db-2 도 맞춰짐), 걸린 시간 표시 |
| `scripts/policy-check.sh <이름>` | Terraform plan 을 Conftest 정책(terraform/policy)으로 검사, plan 파일은 즉시 삭제 |
| `scripts/cost-report.py` | broker VM 목록 x config/pricing.yaml 로 docs/cost.md 생성 (월·사용자당·10배 규모) |
| `scripts/cost-report.py` | broker VM 목록 x config/pricing.yaml 로 docs/cost.md 생성 (월·사용자당·10배 규모) |
| `scripts/cost-report.py` | broker VM 목록 x config/pricing.yaml 로 docs/cost.md 생성 (월·사용자당·10배 규모) |
| `scripts/setup-lb.sh` | Nginx 분산·헬스체크·proxy_cache (`off` 로 캐시 끄기) |
| `scripts/setup-monitoring.sh` | Prometheus·Alertmanager·Grafana, 알림 규칙 |
| `scripts/harden-ssh.sh` | SSH 비밀번호 접속 끄기 (키로만) |
| `scripts/setup-firewall.sh` | 서버별 ufw (기본 차단, 필요한 출처·포트만 허용) |
| `scripts/bootstrap.sh` | 위 6개를 순서대로 |
