# LeakGuard

저장소: https://github.com/kjenny999/infra_structure.final

여러 팀이 함께 쓰는 클라우드 계정에서 방치된 자원을 찾아 정리하는 FinOps 서비스.
정리 권한이 사고가 되지 않도록 보안(1순위)과 가용성(2순위)을 지키는 인프라를 Terraform으로 구축한다.

보고서: [docs/REPORT.md](docs/REPORT.md) (구성도, 설계 근거, 측정, 시나리오, AI 활용, 비용)

## 주요 수치

| 구분 | 개선 전 | 개선 후 |
| --- | --- | --- |
| S4 키 유출: 유출 자격증명으로 성공한 생성·태그 변경·삭제 | 채굴 VM 2대, 태그 2건, 정상 서버 1대 삭제 | 0건 (공격 요청 12건 모두 403) |
| S4: 감지 → 자격증명 무력화 | 5분 39초 | 1분 5초 |
| S1 DB 장애: 잘못 지운 운영 서버 | 2대 (lb-1, db-2) | 0대 |
| S1: 서비스 영향 / 에러 버짓 소진 | 전체 중단 11분 44초 / 약 27% | 약 30초 부분 오류 / 약 0.5% |
| DB 페일오버 (Keepalived VIP) | - | 6초 (복귀 5초) |
| 성능 (200명, 캐시 켬) | - | p95 26.82ms, 오류 0% (캐시 없이 한계 초당 약 300건) |
| 백업·복구 | - | RPO 약 1분 36초, RTO 6분 52초 |
| 재현 | - | destroy 41.9초 → apply 2분 18초 → bootstrap 113초 |

시연 영상: 제출 zip 에 포함 (`32231091_demo_S1_failclosed.mp4`, 1분 21초). 손님 30명의 요청을 보내는 중에 보호 목록 DB(db-1)를 멈추면, VIP 가 db-2 로 넘어가 서비스가 이어지고 청소 직원은 서버를 지우는 대신 멈춘다(WorkerHalted, terraform plan No changes). 영상에는 IP 가 보이지 않도록 콘솔 VM 목록과 창구별 처리량 패널을 넣지 않았다.

## 구성도

외부(관리자 VPN)에서 들어오는 곳은 정문(lb) 하나, 클라우드 API 를 부르는 곳은 broker 하나다. 자세한 설계 근거는 [docs/REPORT.md](docs/REPORT.md) 2장.

```mermaid
flowchart LR
  PC["관리자 PC (VPN)"] -- "80" --> LB["lb-1 Nginx<br/>분산 + 캐시"]
  K6["k6-1 (sandbox)"] -- "80" --> LB
  LB --> A1["app-1"] & A2["app-2"]
  A1 & A2 -- "3306" --> VIP(("DB VIP"))
  W["worker-1<br/>청소 직원"] -- "3306" --> VIP
  VIP --> D1["db-1 주"]
  VIP -.장애 시.-> D2["db-2 복제·백업"]
  D1 -- 복제 --> D2
  W -- "9000 토큰" --> B["broker-1<br/>키 보관"]
  B -- "허용 목록만" --> CS["Solid Cloud API"]
  MON["mon-1<br/>Prometheus · Grafana"] -. 수집 .-> LB & A1 & A2 & D1 & D2 & W & B
```

## 문서

| 문서 | 내용 |
| --- | --- |
| [docs/REPORT.md](docs/REPORT.md) (PDF: docs/REPORT.pdf) | 최종 보고서 |
| [docs/slo.md](docs/slo.md), [docs/cost.md](docs/cost.md) | SLI·SLO, 비용 |
| [scenarios/](scenarios/) | 시나리오별 타임라인, 전후 비교, 포스트모템 |
| [evidence/](evidence/) | 성능·백업·정적 분석·정책 검사 결과 |
| [ai-log.md](ai-log.md), [THIRD_PARTY.md](THIRD_PARTY.md) | AI 활용 기록, 오픈소스 목록 |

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
| `scripts/setup-lb.sh` | Nginx 분산·헬스체크·proxy_cache (`off` 로 캐시 끄기) |
| `scripts/setup-monitoring.sh` | Prometheus·Alertmanager·Grafana, 알림 규칙 |
| `scripts/harden-ssh.sh` | SSH 비밀번호 접속 끄기 (키로만) |
| `scripts/setup-firewall.sh` | 서버별 ufw (기본 차단, 필요한 출처·포트만 허용) |
| `scripts/bootstrap.sh` | 위 6개를 순서대로 |
