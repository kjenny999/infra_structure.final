"""LeakGuard 비용 계산: broker 의 VM 목록(JSON, 표준 입력) x config/pricing.yaml -> docs/cost.md (Markdown)
사용법: (broker /vms JSON) | py scripts/cost-report.py config/pricing.yaml > docs/cost.md"""
import json
import re
import sys

sys.stdout.reconfigure(encoding="utf-8")
HOURS, USERS, ROOT_GB = 730, 300, 20          # 한 달 730시간, 사용자 300명(기획서), 루트 디스크 20GB(Terraform)
PEAK, SAFETY, CACHE_HIT, KNEE = 50, 1.5, 0.896, 300  # 기획서 피크 RPS, 안전율, 6단계 캐시 적중률·무릎(캐시 끔)

text = open(sys.argv[1], encoding="utf-8").read()
def price(key, default):
    m = re.search(rf"(?im)^\s*{key}\s*:\s*([0-9.]+)", text)
    return float(m.group(1)) if m else default
P = {"Small": price("Small", 70), "Medium": price("Medium", 140), "Large": price("Large", 280)}
GB, IP = price("storage[a-z_]*", 0.3), price("ip[a-z_]*", 7)

def offering(v):
    name = (v.get("offering") or "").lower()
    return next((k for k in ("Large", "Medium", "Small") if k.lower() in name), "Small")
def role(v):
    parts = v["name"].split("-")
    return "-".join(parts[1:3]) if len(parts) > 2 else v["name"]
def vm_h(v):
    return P[offering(v)]
def full_h(v):
    return vm_h(v) + ROOT_GB * GB + IP
def won(x):
    return f"{x:,.0f}"

vms = sorted(json.load(sys.stdin)["vms"], key=lambda v: v["name"])
svc = [v for v in vms if role(v).split("-")[0] not in ("attacker", "k6", "miner")]
test = [v for v in vms if role(v).split("-")[0] in ("attacker", "k6")]
svc_h = sum(full_h(v) for v in svc)
test_h = sum(full_h(v) for v in test)
extra = [v for v in svc if role(v) in ("broker-1", "db-2")]
extra_h = sum(full_h(v) for v in extra)
small_full = P["Small"] + ROOT_GB * GB + IP

print("# LeakGuard 비용과 상용화 검토\n")
print(f"- 단가: `config/pricing.yaml` (시간당 원: Small {won(P['Small'])}, Medium {won(P['Medium'])}, Large {won(P['Large'])}, 디스크 {GB}/GB, IP {won(IP)}). Solid Cloud 실제 청구가 아닌 가정 단가")
print(f"- 서버 목록: broker 조회 결과 (lg- VM {len(vms)}대), 각 VM 에 루트 디스크 {ROOT_GB}GB, IP 1개, 한 달 {HOURS}시간\n")

print("## 1. 서비스 운영 비용 (서버별)\n")
print("| 서버 | 사양 | VM | 디스크 | IP | 시간당 | 월 |")
print("| --- | --- | --- | --- | --- | --- | --- |")
for v in svc:
    print(f"| {role(v)} | {offering(v)} | {won(vm_h(v))} | {ROOT_GB * GB:g} | {won(IP)} | {won(full_h(v))} | {won(full_h(v) * HOURS)} |")
print(f"| **합계 ({len(svc)}대)** | | | | | **{won(svc_h)}** | **{won(svc_h * HOURS)}** |\n")

print("## 2. 핵심 숫자\n")
print("| 항목 | 값 | 계산 |")
print("| --- | --- | --- |")
print(f"| 월 운영비 | {won(svc_h * HOURS)}원 | 시간당 {won(svc_h)}원 x {HOURS}시간 |")
print(f"| 사용자당 월 비용 | {won(svc_h * HOURS / USERS)}원 | 월 운영비 / {USERS}명 |")
print(f"| 보안·가용성 추가 비용 (broker + db-2) | 월 {won(extra_h * HOURS)}원 ({extra_h / svc_h:.0%}) | 키를 worker 에서 분리(broker), 보호 목록 DB 이중화(db-2) |")
print(f"| 시험용 서버 (attacker, k6, 서비스 외) | 월 {won(test_h * HOURS)}원 | 과제 기간에만 운영 |\n")

print("## 3. 사고 비용과 비교\n")
print(f"- S4 개선 전: 유출 키로 만든 채굴 VM 2대 = 시간당 {won(2 * small_full)}원, 못 찾고 한 달 두면 {won(2 * small_full * HOURS)}원 (VM 요금만이면 {won(2 * P['Small'] * HOURS)}원)")
print(f"- S1 개선 전: 정문과 복제 DB 삭제로 11분 44초 전체 중단, 에러 버짓 약 27% 소진. 복구에 사람 손이 필요한 작업 6단계")
print(f"- 개선에 드는 추가 비용(broker + db-2)은 월 {won(extra_h * HOURS)}원으로, 채굴 VM 2대를 한 달 못 찾았을 때와 비슷하다. 보안 1순위·비용 양보라는 우선순위에 맞는 선택이다.\n")

need = PEAK * 10 * SAFETY
app_load = need * (1 - CACHE_HIT)
lb_up = P["Medium"] - P["Small"]
add_h = lb_up + small_full
print("## 4. 사용자가 10배(3,000명)가 되면\n")
print(f"- 피크 요청: 기획서 {PEAK} RPS x 10 = {PEAK * 10} RPS, 안전율 {SAFETY} 를 곱하면 {need:,.0f} RPS")
print(f"- 창구(app)에 가는 요청: 캐시 적중 {CACHE_HIT:.1%} (6단계) 이면 약 {app_load:,.0f} RPS. 캐시 없이 창구 2대가 버틴 한계 약 {KNEE} RPS(6단계 stress) 안이라 창구 수는 충분하다")
print(f"- 먼저 막히는 곳: 정문(Nginx). stress 에서 연결 한도 768 이 먼저 찼다 → worker_connections 상향 + lb 를 Medium 으로")
print(f"- 캐시가 만료되는 순간(10초마다)의 몰림과 N+1 여유를 위해 창구 1대 추가 (app_count = 3, 코드 한 줄)")
print(f"- 추가 비용: lb 사양 상향 시간당 {won(lb_up)}원 + 창구 1대 {won(small_full)}원 = 월 {won(add_h * HOURS)}원")
print(f"- 결과: 월 {won((svc_h + add_h) * HOURS)}원, 사용자당 {won((svc_h + add_h) * HOURS / (USERS * 10))}원 (지금의 약 {((svc_h + add_h) / (USERS * 10)) / (svc_h / USERS):.0%})\n")

print("## 5. 규모가 커질 때의 위험\n")
print("- broker 가 단일 서버다: 키를 한곳에 모은 대가로, broker 장애 시 정리가 멈추고(fail-closed) broker 침해 시 키가 노출된다 → 이중화와 외부 비밀 관리 도구 필요")
print("- 장부(DB) 쓰기는 db-1 하나: db-1 장애 동안 정리가 멈춘다(7-4 에서 확인). 방치 자원 비용은 그동안 계속 샌다")
print("- 고객사가 여러 곳이 되면 계정마다 키가 생긴다: 고객별 broker 분리 또는 고객별 허용 목록과 감사 로그 분리가 필요")
print("- Solid Cloud(CloudStack)에는 IAM 이 없어 키 권한을 줄일 수 없다: broker 같은 중간 관문이 규모와 상관없이 필요하다")
