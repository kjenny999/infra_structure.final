# AI 활용 기록

| 날짜 | 맡긴 일 | 어떻게 확인했나 | AI가 틀린 점 / 내가 고친 점 |
| --- | --- | --- | --- |
| 2026-12-12 | 과제 기획(시나리오 S4·S1, 서버 구성, 저장소 구조)과 작업 체크리스트 작성 | 과제 안내서·주차별 실습 자료와 대조 | PowerShell에서 Git Bash 전용 명령(`mkdir -p {a,b}`)이 실패 → Git Bash로 바꿔 실행 |
| 2026-12-12 | Terraform 기본 파일(provider·variables·data)과 cloud-init 템플릿 작성 | 9주차 완성본과 비교, plan·apply·SSH 접속으로 확인 | 처음 안은 template_filter=executable, offering .name 이었으나 9주차 기준 featured, .id 로 수정 |
| 2026-12-13 | 모듈 구조로 10대 배포, destroy→apply 재현, Shared Network VIP 시험 | plan 확인 후 apply, 콘솔·state list·SSH로 확인 | (있으면 기록) |
| 2026-12-13 | MariaDB 주-복제 설정과 setup-replication.sh | SHOW SLAVE STATUS, db-1 쓰기 → db-2 읽기로 확인 | (있으면 기록) |
| 2026-12-13 | Keepalived VIP(유니캐스트, MariaDB 상태 감시)와 setup-vip.sh | worker에서 1초 간격 nc로 MariaDB 정지 시 페일오버 시간 측정 | 3주차 기본(멀티캐스트) 대신 Shared Network 공용 환경을 고려해 유니캐스트로 변경 |
| 2026-12-13 | Nginx 로드밸런서·헬스체크·proxy_cache와 setup-lb.sh, 4단계용 임시 백엔드 | curl로 번갈아 분산, MISS→HIT, app-2 정지 시 200 유지 확인 | (있으면 기록) |
