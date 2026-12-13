# 8-3 Terraform 정적 분석 결과

| 도구 | 범위 | 조치 전 | 조치 후 |
| --- | --- | --- | --- |
| Checkov 3.4.14 | terraform, secrets | 적용된 검사 자원 0, 실패 0, 비밀 0 | 같음 |
| TFLint 0.55.1 (terraform 규칙 preset all) | 루트, sandbox, 모듈 6개 | Warning 10, Notice 49 | Warning 0, Notice 49 |

## Checkov
- secrets 검사 0건: 코드에 키, 비밀번호 값이 없다 (비밀은 ~/.leakguard.env 와 put-secret.sh 로만 주입)
- 도구 한계: Checkov 에는 CloudStack 공급자용 정책이 없어 적용된 검사가 0개였다. 그래서 TFLint(범용 규칙)와 Conftest(직접 작성한 정책, 8-4)로 보완했다.

## TFLint 항목별 조치
| 규칙 | 등급 | 결정 | 이유 |
| --- | --- | --- | --- |
| terraform_unused_declarations (security_mode) | Warning | 고침: 변수 삭제 | 모드 전환은 scripts/deploy-worker.sh [after or before] 로 바뀌었다. 남겨 두면 Terraform 으로 모드를 바꾼다는 오해를 준다 |
| terraform_unused_declarations (sandbox 의 app_count, data medium) | Warning | 고침: 삭제 | sandbox 를 루트에서 복사할 때 딸려 온 것. sandbox 에는 창구와 Medium 서버가 없다 |
| terraform_required_version (모듈) | Warning | 고침: required_version >= 1.6.0 추가 | 다른 Terraform 버전으로 실행할 때 생기는 문제를 미리 막는다 |
| terraform_documented_variables, terraform_documented_outputs | Notice | 고치지 않음 | 동작·보안 영향이 없는 문서화 권고. 모듈 공통 변수의 뜻은 README 로 대신한다 |

조치 후 terraform validate 통과, terraform plan 은 루트와 sandbox 모두 No changes (인프라 변경 없음).
