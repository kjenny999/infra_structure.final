# 8-4 Policy as Code (Conftest) 결과

- 도구: Conftest 0.55.0 (OPA, Rego v1 문법), 정책: terraform/policy/leakguard.rego
- 입력: terraform plan → terraform show -json (루트, sandbox). plan 파일은 변수 값을 담을 수 있어 검사 후 즉시 삭제 (scripts/policy-check.sh)
- 이유: Checkov 에 CloudStack 정책이 없어(8-3) 서비스에 필요한 규칙을 직접 작성

| 규칙 | 내용 | 이유 |
| --- | --- | --- |
| LG-1 이름표 | 모든 VM·디스크는 lg- 로 시작 + project 태그 | 정리 작업자는 lg- 자원만 보고, 비용은 project 태그로 집계한다. 이름표 없는 자원은 정리·비용 집계에서 빠지는 유령 자원이 된다 |
| LG-2 완전 삭제 | 모든 VM 은 expunge = true | 지운 VM 이 휴지통에 남으면 디스크·IP 비용이 계속 샌다 |

| 검사 | 루트 | sandbox |
| --- | --- | --- |
| 현재 코드 | 통과 | 통과 |
| 위반 예시 (이름 test-no-prefix, 태그 없음, expunge=false) | 3건 모두 FAIL | - |
| 위반 예시 삭제 후 | 통과, terraform plan No changes | 통과 |
