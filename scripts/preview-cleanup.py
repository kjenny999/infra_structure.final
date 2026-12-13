"""before 모드 미리보기: 청소 직원이 무엇을 지울지 출력만 한다 (아무것도 지우지 않음).
worker 서버에서 실행: 인자 = db-1 IP (before 모드의 DB_HOST)"""
import sys
sys.path.insert(0, "/opt/leakguard/worker")
import worker as w

w.DB["host"] = sys.argv[1]            # before 모드처럼 db-1 직접 (자기 장부 서버 보호 규칙도 이 IP 기준)
cloud = w.ViaBroker()                 # 조회만 broker 로 (삭제 요청 없음)
res = w.normalize(cloud.vms(), cloud.volumes())
protected = w.read_protected(w.db_connect())
normal = {r["name"] for r in w.judge_before(res, protected)}
failopen = {r["name"] for r in w.judge_before(res, set())}

print(f"{'이름':34} {'종류':4} {'owner':15} {'보호':4} {'평소 before':11} {'DB 장애 시 before'}")
for r in sorted(res, key=lambda x: x["name"]):
    print(f"{r['name']:34} {r['kind']:4} {r['tags'].get('owner', '-'):15} "
          f"{'O' if r['name'] in protected else '-':4} "
          f"{'삭제' if r['name'] in normal else '-':11} {'삭제' if r['name'] in failopen else '-'}")
print(f"\n보호 목록 {len(protected)}개: {', '.join(sorted(protected))}")
print(f"평소 before 삭제 {len(normal)}개 / DB 장애 시 before 삭제 {len(failopen)}개")
