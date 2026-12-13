# AI 활용 기록

| 날짜 | 맡긴 일 | 어떻게 확인했나 | AI가 틀린 점 / 내가 고친 점 |
| --- | --- | --- | --- |
| 2026-12-12 | 과제 기획(시나리오 S4·S1, 서버 구성, 저장소 구조)과 작업 체크리스트 작성 | 과제 안내서·주차별 실습 자료와 대조 | PowerShell에서 Git Bash 전용 명령(`mkdir -p {a,b}`)이 실패 → Git Bash로 바꿔 실행 |
| 2026-12-12 | Terraform 기본 파일(provider·variables·data)과 cloud-init 템플릿 작성 | 9주차 완성본과 비교, plan·apply·SSH 접속으로 확인 | 처음 안은 template_filter=executable, offering .name 이었으나 9주차 기준 featured, .id 로 수정 |
| 2026-12-13 | 모듈 구조로 10대 배포, destroy→apply 재현, Shared Network VIP 시험 | plan 확인 후 apply, 콘솔·state list·SSH로 확인 | - |
| 2026-12-13 | MariaDB 주-복제 설정과 setup-replication.sh | SHOW SLAVE STATUS, db-1 쓰기 → db-2 읽기로 확인 | - |
| 2026-12-13 | Keepalived VIP(유니캐스트, MariaDB 상태 감시)와 setup-vip.sh | worker에서 1초 간격 nc로 MariaDB 정지 시 페일오버 시간 측정 | 3주차 기본(멀티캐스트) 대신 Shared Network 공용 환경을 고려해 유니캐스트로 변경 |
| 2026-12-13 | Nginx 로드밸런서·헬스체크·proxy_cache와 setup-lb.sh, 4단계용 임시 백엔드 | curl로 번갈아 분산, MISS→HIT, app-2 정지 시 200 유지 확인 | - |
| 2026-12-13 | 서버 주소 확인 명령 안내 | 실행 결과 Error: Unexpected argument | terraform output 은 이름을 하나만 받는데 두 개(lb_ip app_ips)를 한 번에 넣은 명령을 제시함 → 하나씩 나눠 실행 |
| 2026-12-13 | Nginx 로드밸런서 설정 틀(lb.conf.tmpl)과 적용 스크립트(setup-lb.sh) 작성 | 스크립트가 적용 전에 nginx -t 로 문법 검사 → 실패 확인, lb.conf 3번째 줄 확인 | 틀의 주석에 치환 자리표시({{UPSTREAM_SERVERS}})를 적어 두어, sed 가 주석 속 자리표시까지 서버 목록으로 바꿈 → 주석이 끊기고 server 줄이 upstream 블록 밖에 놓여 nginx -t 실패. 주석에서 자리표시를 지우고 재적용. reload 전에 nginx -t 를 거치게 한 덕분에 서비스 중단은 없었음 |
| 2026-12-13 | 방화벽 적용 후 포트 점검 명령 안내 | 4개 포트가 모두 '막힘'으로 나와 lb:80 까지 막힌 것처럼 보임 → 출력 위의 'nc: command not found' 확인 | Windows Git Bash 에 없는 nc 로 점검 명령을 제시함. 명령이 실패해도 '|| echo 막힘' 으로 빠져 거짓 결과가 성공처럼 보였음 → bash 내장 /dev/tcp 로 바꾼 knock 함수로 재점검, 서버 안(Ubuntu)에서 도는 nc 는 그대로 사용 |
| 2026-12-13 | Prometheus 수집 설정·알림 규칙(alerts.yml)·Alertmanager·Grafana 설치 스크립트(setup-monitoring.sh), Grafana 대시보드(1860) 연결 | promtool check config 통과, Grafana Explore 에서 up=1 (10대), k6-1 node_exporter 정지 → Alert rules 에서 InstanceDown Normal→Pending→Firing → 재시작 후 Normal 확인 | ① 방화벽 스크립트가 sandbox 서버에 mon 의 9100 허용을 빠뜨려 수집 대상 2개 down → 규칙 추가 후 10개 up ② Prometheus 화면(:9090/targets)으로 확인하라고 안내했으나 Ubuntu 패키지판은 웹 UI 가 없어 404 → Grafana Explore·Alerting 과 HTTP API 로 대체 ③ 대시보드 가져올 때 데이터 소스를 고르는 칸이 있다고 안내했으나 최신 1860 은 가져온 뒤 대시보드 상단 변수에서 고르는 방식 |
| 2026-12-13 | 원상복구 스크립트(bootstrap.sh), SSH 비밀번호 끄기(harden-ssh.sh), README 재현 절차, THIRD_PARTY 정리 | 본 단지 destroy → apply → bootstrap 후 curl 로 분산·캐시 확인, 비밀번호 SSH 시도 시 Permission denied (publickey) | - |
| 2026-12-13 | DB 스키마(resources·protected·actions·audit_log), 모의 자원 4,000건 seed, 내부 단가표, 최소 권한 계정, setup-db.sh | db-2 에서 건수(2400/1200/400, 방치 약 5%)와 보호 목록 4건 확인, lg_worker 로 protected DELETE 시 ERROR 1142 거부 확인 | - |
| 2026-12-13 | 대시보드 API(Flask, /api/teams/cost·/api/summary·/healthz·/metrics), systemd 근무표, deploy-api.sh, 에러율 알림 규칙 | 각 app 에서 healthz ok·200, lb 경유 X-Served-By 번갈아·MISS→HIT, Prometheus targets 12개 up | - |
| 2026-12-13 | 열쇠 경비실(broker: 허용 목록·토큰 15분·감사 로그), 청소 직원(worker: before/after 모드, fail-open/closed, 차단기), put-secret.sh, 보안 알림 규칙 | worker 에서 401·403 응답과 audit.jsonl 기록, after 모드 worker 에 키 0, 미끼 디스크 10분 후 broker 경유 삭제와 actions·audit 기록 확인 | - |
| 2026-12-13 | 6단계 성능 측정: k6 대본(load/lg.js), setup-k6.sh, run-k6.sh, Prometheus remote write·native histogram, 부하 대시보드 | baseline, 계단식(캐시 켬/끔), N+1(app-1 2분 중지), stress(캐시 끔) 결과 JSON 과 Grafana 캡처로 확인. 200 VU 까지 SLO 유지, 캐시로 p50 15.8→1.83ms, N+1 오류 0% | 요약 |
| 2026-12-13 | S4 공격 대본(attack.py) | AI 대본이 VM 생성(1~2분)이 끝난 뒤에 owner 태그를 붙여서, 그 사이 before 청소 직원이 태그 없는 miner-1 을 삭제함(경쟁 조건). startvm=False 로 만들고 태그 후 시작하도록 수정. 기록: scenarios/s4-key-leak/trial-1 | AI 틀림 |
| 2026-12-13 | S4 복구 절차 안내 | AI가 준 복구 순서에 setup-vip.sh 누락, 복구 확인도 DB를 안 거치는 /healthz 로 안내 → 새 app-2 가 약 5시간 503. ip route 와 lg-vip-route 부재로 발견, 절차 수정 | AI 틀림 |
| 2026-12-13 | Grafana 부하 대시보드 만드는 법 | AI가 "Add visualization 버튼"으로 안내했으나 Grafana 13 에는 그 버튼이 없음(오른쪽 Add 창의 Panel 로 바뀜). 패널 6개를 손으로 만드는 대신 대시보드 JSON 파일을 만들어 Grafana API 로 올리는 방식으로 바꿈 → 저장소에 config/grafana/leakguard-load.json 이 남아 재현성도 확보 | AI 틀림 |
| 2026-12-13 | N+1 그래프 해석 | 1.3K req/s 가짜 봉우리와 끊기지 않는 VU 선을 AI가 "같은 testid 재사용 + remote write 지표가 끝난 뒤 5분간 남는 현상"으로 설명. run-k6.sh 가 testid 뒤에 시작 시각(HHMM)을 붙이도록 수정, 캡처는 시험 구간에 맞춰 찍음 | AI 보완 |
| 2026-12-13 | N+1 그래프 해석 | AI가 p95 52ms 봉우리(08:26)를 app-1 중지 순간으로 해석했으나, timeline(08:27:55 중지)과 대조하니 시험 시작 순간이었음. 실제 중지 구간에는 p95 변화 없음 | AI 틀림 |
| 2026-12-13 | N+1 증거 보강 | CPU 패널로는 창구 중지가 안 보임(부하가 작아 CPU 0~5%). AI 제안으로 창구별 처리량 패널(lg_http_requests_total by instance) 추가 → 중지 2분 동안 app-1 선이 끊기고 app-2 가 약 2배가 되는 것을 확인 | 확인 |
| 2026-12-13 | stress 병목 분석 | AI가 k6 결과(오류 22.8%), Grafana(VU 약 390 에서 평평), Nginx 로그(5xx 0건, "768 worker_connections are not enough")를 묶어 병목을 창구 동시 처리 수(1차) → Nginx 연결 한도(2차)로 판단. 창구 CPU 최대 약 70% 로 계산 능력은 여유가 있었음을 그래프로 확인 | 확인 |
| 2026-12-13 | 범위 줄이기 | 채점 기준(안내서 6장)과 대조해 점수 영향 없는 작업을 AI와 함께 제외: GitHub Actions(Conftest 로 같은 2점), 시연 영상, S1 단독 재현(S1 주입을 MariaDB 정지로 대체), S4 배경 트래픽(N+1 실측으로 대체). 대신 병목 분석용 stress 시험 추가 | 결정 |
| 2026-12-13 | HighCPU 알림 원인 분석 | 노트북 재시작 뒤 HighCPU(attacker, mon, worker, app-1) 발생. AI가 서버 시각(06:1x UTC)과 py3clean·unattended-upgrade 프로세스로 Ubuntu 자동 업데이트로 판단. 훈련 기간 apt-daily 타이머를 끔 | 확인 |
| 2026-12-13 | 업데이트 끝날 때까지 기다리는 명령 | AI가 준 대기 명령이 끝나지 않는 구조였음: 검색어 unattended-upgr 가 항상 떠 있는 unattended-upgrade-shutdown 과 검색 명령 자신(bash -c)까지 잡음. 검색어를 "apt[.]systemd[.]daily" 로 바꿔 수정 | AI 틀림 |
| 2026-12-13 | 위험 상태 발견 | 7-3 준비에서 청소 직원을 before 로 바꾼 채 자리를 비움. 상태 점검에서 SECURITY_MODE=before 를 발견해 즉시 after 로 되돌림(삭제 0건, terraform plan 변화 없음). 이후 "before 상태로 자리 비우지 않기"를 절차에 명시 | 확인 |
| 2026-12-13 | restore.sh | AI 스크립트가 root 전용(700) 백업 폴더의 파일 패턴을 sudo 밖에서 풀어 백업을 못 찾고, 빈 경로로 sudo cat 이 입력을 기다리며 멈춤. sh -c 안에서 찾도록 수정 + 못 찾으면 작업 전에 종료하도록 보호 | AI 틀림 |
| 2026-12-13 | SLO 문서 초안 | AI가 6·7·8-1 측정값으로 SLI·SLO 표와 에러 버짓 소진율을 계산(14주차 공식). S1 개선 후 30초·45% 와 8-1 중 API 정상은 추정이라 표에 그렇게 표시하고 그래프와 대조 | 확인 |
| 2026-12-13 | 정적 분석 | Checkov 가 CloudStack 정책이 없어 적용 0건(도구 한계)인 것을 JSON 요약으로 확인 → AI 제안으로 TFLint 추가. Warning(미사용 변수, required_version)은 고치고 Notice(설명 누락)는 사유 기록. 조치 후 validate 통과, plan No changes 로 인프라 영향 없음 확인 | 확인 |
| 2026-12-13 | Conftest 정책 | AI가 LG-1(lg- 이름·project 태그), LG-2(expunge) Rego 초안 작성 → 위반 예시 VM 을 plan 에만 넣어 3건 모두 FAIL 확인, 삭제 후 통과·No changes 확인. plan.json 에 변수 값이 들어갈 수 있어 PC 에서만 검사하고 즉시 삭제 | 확인 |
| 2026-12-13 | 비용 계산 | AI가 broker VM 목록 x pricing.yaml 로 계산하는 스크립트 작성. 월 운영비·사용자당·보안 추가 비용·10배 규모를 6단계 실측(캐시 적중률, stress 무릎, Nginx 연결 한도)과 기획서 규모 가정으로 계산. 서버 수·사양을 콘솔과 대조 | 확인 |
| 2026-12-13 | broker 지표·BrokerDeniedBurst 알림 규칙 | S4 개선 후 훈련에서 공격 요청 12건이 모두 403 으로 막혔는데 알림이 울리지 않음 → Prometheus 에 직접 질의해 broker 원값(4)과 알림 계산값(약 0)을 비교 | AI가 만든 지표가 시작 시 0 으로 초기화되지 않고, 허용 목록 밖 요청을 경로마다 새 시계열로 기록함. Prometheus increase() 는 새 시계열의 첫 증가를 세지 못해 1초 안에 몰린 공격을 "증가 없음"으로 계산(새 경로를 시도할수록 안 보이는 구조). 시계열을 0 으로 미리 만들고 not_in_allowlist 한 이름으로 기록하도록 수정 → 2차 훈련에서 1분 21초 만에 감지 |
| 2026-12-13 | worker 토큰 처리 | 지표 점검 중 공격이 없는데도 거부 5건 발견 → worker 일지에서 매 바퀴 401 확인 | broker 재시작 뒤 worker 가 만료 전 옛 토큰을 계속 써서 최대 15분 동안 정리 불가(AI 코드가 401 시 재발급하지 않음). 출입 암호 교체 같은 대응 절차의 부작용. 401 이면 토큰을 다시 받아 1회 재시도하도록 수정 |
| 2026-12-13 | WorkerHalted 원인 분석 (자동 업데이트 후) | 아무 작업 없이 WorkerHalted 발생 → ip route get 결과 via 10.0.0.1(기본 게이트웨이), 네트워크 관리자 재시작 시각과 업데이트 시각 대조 | 자동 업데이트가 systemd-networkd 를 재시작하며 손으로 넣은 VIP 경로를 지움. after 정리 작업자는 설계대로 삭제 없이 멈춤(같은 시각 before 였다면 lb-1, db-2 삭제 = S1 이 공격 없이 실제로 성립). AI가 처음 제안한 대책(ManageForeignRoutes=no)은 재발을 막지 못함 → 경로 재설치 + 훈련 기간 자동 업데이트 중지, 1분 지킴이 타이머 설계 |
| 2026-12-13 | k6 설치 | k6 v2.4.0 설치 후 경고 확인 | AI 설치 스크립트가 latest 를 받음. experimental-prometheus-rw 가 v3 에서 제거 예정이라 버전을 v2.4.0 으로 고정(재현성) |
