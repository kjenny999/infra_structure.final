# 사용한 오픈소스

| 이름 | 버전 | 라이선스 | 출처 |
| --- | --- | --- | --- |
| Terraform | 1.16.4 | BUSL-1.1 | https://github.com/hashicorp/terraform |
| CloudStack Terraform provider | 0.5.x | MPL-2.0 | https://github.com/cloudstack/terraform-provider-cloudstack |
| gitleaks | 8.30.1 | MIT | https://github.com/gitleaks/gitleaks |
| Ubuntu (서버 OS) | 24.04 LTS | 여러 오픈소스 라이선스 | https://ubuntu.com |
| Nginx | 1.24.0 (Ubuntu 패키지) | BSD-2-Clause | https://nginx.org |
| MariaDB | 10.11.14 (Ubuntu 패키지) | GPL-2.0 | https://mariadb.org |
| Keepalived | 2.2.8 (Ubuntu 패키지) | GPL-2.0 | https://www.keepalived.org |
| Prometheus | 2.45.3 (Ubuntu 패키지, 웹 UI 미포함) | Apache-2.0 | https://github.com/prometheus/prometheus |
| Prometheus node_exporter | 1.7.0 (Ubuntu 패키지) | Apache-2.0 | https://github.com/prometheus/node_exporter |
| Prometheus Alertmanager | 0.26.0 (Ubuntu 패키지) | Apache-2.0 | https://github.com/prometheus/alertmanager |
| Grafana | 13.4.0 (Grafana 공식 apt 저장소) | AGPL-3.0 | https://github.com/grafana/grafana |
| Grafana 대시보드 1860 (Node Exporter Full) | 2026-10-31 갱신판 | Apache-2.0 | https://grafana.com/grafana/dashboards/1860 |
| Python (http.server, 4단계 임시 백엔드) | 3.12 (Ubuntu 패키지) | PSF-2.0 | https://www.python.org |
| Flask | 3.0.3 | BSD-3-Clause | https://github.com/pallets/flask |
| PyMySQL | 1.1.1 | MIT | https://github.com/PyMySQL/PyMySQL |
| prometheus-client (Python) | 0.20.0 | Apache-2.0 | https://github.com/prometheus/client_python |
| gunicorn | 22.0.0 | MIT | https://github.com/benoitc/gunicorn |
| PyYAML | 6.0.2 | MIT | https://github.com/yaml/pyyaml |
| requests | 2.32.3 | Apache-2.0 | https://github.com/psf/requests |
| k6 | 2.4.0 | AGPL-3.0 | https://github.com/grafana/k6 |
| cs (CloudStack Python 클라이언트) | (설치된 버전) | BSD-3-Clause | https://github.com/exoscale/cs |
| Checkov | 3.4.14 | Apache-2.0 | https://github.com/bridgecrewio/checkov |
| TFLint | 0.55.1 | MPL-2.0 | https://github.com/terraform-linters/tflint |
| Conftest | 0.55.0 | Apache-2.0 | https://github.com/open-policy-agent/conftest |

## 라이선스 조건 확인

- GPL-2.0 (MariaDB, Keepalived), AGPL-3.0 (Grafana, k6): 수정하지 않은 공식 패키지를 별도 프로그램으로 설치해 사용했다. 이 저장소에는 그 소스나 수정본을 넣지 않았고 우리 코드와 한 프로그램으로 묶어 배포하지 않으므로, 소스 공개 의무가 생기는 배포·네트워크 제공 조건에 해당하지 않는다고 판단했다.
- BUSL-1.1 (Terraform): 인프라를 만드는 도구로만 사용했고 Terraform 자체를 경쟁 서비스로 제공하지 않는다.
- 그 밖의 MIT, BSD, Apache-2.0, MPL-2.0 도구는 이 표에 이름, 버전, 라이선스, 출처를 밝히는 것으로 고지했다.
- Grafana 대시보드 1860 은 가져와 그대로 사용했고 저장소에는 포함하지 않았다. config/grafana/leakguard-load.json 은 직접 만든 대시보드다.
