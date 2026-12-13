# 시나리오 1 (S4): 과권한 정리 키 유출 — 전후 비교

- 개선 전 재현: 2026-12-13 09:38~09:51 KST (timeline: `before/timeline.csv`, 1차 시도 기록: `trial-1/`)
- 개선 후 재현: 2026-12-13 16:13~16:34 KST (timeline: `after/timeline.csv`)
- 안전 규칙: 커밋한 키는 가짜 키, 공격은 내 프로젝트의 lg- 자원에만, "유출 키"는 진짜 키를 대신 사용한 연극

| 항목 | 개선 전 (before) | 개선 후 (after) |
| --- | --- | --- |
| 키 유출 경로 | 키가 든 설정 파일 커밋 성공 (자물쇠 없음) | gitleaks pre-commit 훅이 커밋 차단 (시도 후 32초에 확인) |
| 공격자의 접근 | 유출 키로 클라우드 API 직접 호출 | attacker 서버 → broker 방화벽 차단. worker 장악을 가정해도 worker 에 클라우드 키 0개 |
| 무단 VM 생성 | 채굴 VM 2대 (Small, 시간당 140원, 방치 시 월 약 102,200원) | 0대 (vm/create 403) |
| 태그 조작 | app 2대 owner 태그 삭제 성공 | 0건 (tags/delete 403) |
| 정상 서버 삭제 | app-2 1대 (태그 삭제 후 1분 55초) | 0대 (vm/destroy 403) |
| 감지 | CloudVmCountJump: 채굴 VM 생성 시작 후 2분 46초 / InstanceDown(app-2): 삭제 후 48초 | BrokerDeniedBurst: 2차 공격 후 1분 21초 (1차 시도는 미발생 → 지표 결함 발견 후 수정) |
| 무력화 | 유출 키 재발급: 커밋 후 8분 33초, 첫 감지 후 5분 39초 | worker 출입 암호 교체, 옛 토큰 401: 감지 후 1분 5초 |
| 복구 | terraform apply 로 app-2 재생성(태그 원상복구). 단, 복구 절차에 setup-vip.sh 누락으로 실제 완전 복구는 15:24 KST (약 5시간 33분 부분 장애) | 복구할 것 없음 (생성·삭제·변경 0) |
| broker 감사 로그 | 해당 없음 (broker 미사용) | 거부 요청 전부 audit.jsonl 에 기록 (not_in_allowlist) |
