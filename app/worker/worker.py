"""LeakGuard 청소 직원(worker). SECURITY_MODE 로 개선 전/후 판단을 바꾼다.

before (개선 전, 시나리오 재현용)
  - 클라우드 키를 직접 들고 있다
  - owner 태그가 없으면 '주인 없는 자원'으로 보고 바로 삭제한다
  - 보호 목록을 못 읽으면 빈 목록으로 보고 계속한다 (fail-open)
after (개선 후)
  - 키 없이 broker 에 부탁한다 (허용 목록, 토큰 15분)
  - 태그가 아니라 상태로 판단: 안 붙은 데이터 디스크가 IDLE_MINUTES 넘게 방치되면 삭제 요청,
    정지된 VM 은 '승인 대기'로 기록만 한다 (삭제는 사람이)
  - 보호 목록을 못 읽으면 정리를 멈춘다 (fail-closed)
  - 1분에 BREAKER_MAX_PER_MIN 건 넘게 지우려 하면 멈춘다 (차단기)
항상
  - 이름이 lg- 로 시작하는 자원만 본다, 자기 자신과 자기 장부 서버(DB_HOST)는 건드리지 않는다
"""
import logging
import os
import socket
import sys
import time

import pymysql
import requests

MODE = os.environ.get("SECURITY_MODE", "after")
INTERVAL = int(os.environ.get("SCAN_INTERVAL", "60"))
IDLE_MINUTES = int(os.environ.get("IDLE_MINUTES", "10"))
BREAKER_MAX = int(os.environ.get("BREAKER_MAX_PER_MIN", "3"))
DB = dict(
    host=os.environ["DB_HOST"], user=os.environ["DB_USER"], password=os.environ["DB_PASSWORD"],
    database="leakguard", connect_timeout=3, read_timeout=5, autocommit=True,
)
PROM_FILE = os.environ.get("PROM_FILE", "/var/lib/prometheus/node-exporter/leakguard_worker.prom")
PRICE = {"Small": 70, "Medium": 140, "Large": 280}
ME = socket.gethostname()

logging.basicConfig(stream=sys.stdout, level=logging.INFO, format="%(asctime)s %(levelname)s [%(message)s]")
log = logging.getLogger("worker")
STATS = {"deleted_total": 0, "halted": 0, "protected_ok": 1, "breaker": 0, "vms": 0}
RECENT_DELETES = []  # 최근 삭제 시각 (차단기용)


# ---------- 클라우드 접근: before 는 직접, after 는 broker 경유 ----------
def tags_of(item):
    return {t["key"]: t["value"] for t in item.get("tags", [])}


class Direct:
    """개선 전: 계정 전권 키를 워커가 직접 들고 있다."""

    def __init__(self):
        from cs import CloudStack
        self.cs = CloudStack(endpoint=os.environ["CS_ENDPOINT"], key=os.environ["CS_API_KEY"],
                             secret=os.environ["CS_SECRET_KEY"])

    def vms(self):
        out = []
        for v in self.cs.listVirtualMachines(listall=True).get("virtualmachine", []):
            if v["name"].startswith("lg-"):
                nic = (v.get("nic") or [{}])[0]
                out.append({"id": v["id"], "name": v["name"], "state": v["state"],
                            "offering": v.get("serviceofferingname"), "ip": nic.get("ipaddress"),
                            "tags": tags_of(v)})
        return out

    def volumes(self):
        out = []
        for v in self.cs.listVolumes(listall=True).get("volume", []):
            if v["name"].startswith("lg-") and v.get("type") == "DATADISK":
                out.append({"id": v["id"], "name": v["name"], "type": v["type"],
                            "size_gb": int(v.get("size", 0)) // (1024 ** 3),
                            "attached": bool(v.get("virtualmachineid")), "tags": tags_of(v)})
        return out

    def delete_vm(self, r):
        self.cs.destroyVirtualMachine(id=r["id"], expunge=True, fetch_result=True)

    def delete_volume(self, r):
        self.cs.deleteVolume(id=r["id"])


class ViaBroker:
    """개선 후: 키가 없다. broker 에 허용된 일만 부탁한다."""

    def __init__(self):
        self.url = os.environ["BROKER_URL"].rstrip("/")
        self.secret = os.environ["WORKER_CLIENT_SECRET"]
        self.token, self.expires = None, 0

    def _headers(self):
        if time.time() > self.expires - 60:
            r = requests.post(f"{self.url}/token", headers={"X-Client-Secret": self.secret}, timeout=5)
            r.raise_for_status()
            self.token, self.expires = r.json()["token"], time.time() + r.json()["expires_in"]
        return {"Authorization": f"Bearer {self.token}"}

    def _get(self, path):
        r = requests.get(f"{self.url}{path}", headers=self._headers(), timeout=30)
        if r.status_code == 401:  # broker 가 재시작돼 토큰이 사라졌으면 새로 받아 한 번 더
            self.expires = 0
            r = requests.get(f"{self.url}{path}", headers=self._headers(), timeout=30)
        return r

    def vms(self):
        r = self._get("/vms")
        r.raise_for_status()
        return r.json()["vms"]

    def volumes(self):
        r = self._get("/volumes")
        r.raise_for_status()
        return r.json()["volumes"]

    def delete_volume(self, r):
        resp = requests.post(f"{self.url}/volume/delete", json={"id": r["id"]}, headers=self._headers(), timeout=30)
        resp.raise_for_status()

    def delete_vm(self, r):
        raise PermissionError("after 모드에서는 VM 삭제를 broker 가 허용하지 않는다 (사람 승인)")


# ---------- 장부 ----------
def db_connect():
    return pymysql.connect(**DB)


def upsert(conn, resources):
    sql = """
    INSERT INTO resources (id, name, kind, source, team, owner, state, attached, size_gb, hourly_cost, idle_since, last_seen)
    VALUES (%s,%s,%s,'cloud',%s,%s,%s,%s,%s,%s, IF(%s, NOW(), NULL), NOW())
    ON DUPLICATE KEY UPDATE name=VALUES(name), team=VALUES(team), owner=VALUES(owner), state=VALUES(state),
      attached=VALUES(attached), size_gb=VALUES(size_gb), hourly_cost=VALUES(hourly_cost), last_seen=NOW(),
      idle_since = IF(%s, COALESCE(idle_since, NOW()), NULL)
    """
    with conn.cursor() as cur:
        for r in resources:
            idle = r["idle"]
            cur.execute(sql, (r["id"], r["name"], r["kind"], r["tags"].get("team"), r["tags"].get("owner"),
                              r["state"], r["attached"], r["size_gb"], r["hourly_cost"], idle, idle))
        cur.execute("DELETE FROM resources WHERE source='cloud' AND last_seen < NOW() - INTERVAL %s SECOND",
                    (INTERVAL * 3,))
        cur.execute("SELECT id, TIMESTAMPDIFF(MINUTE, idle_since, NOW()) AS idle_min FROM resources "
                    "WHERE source='cloud' AND idle_since IS NOT NULL")
        return {row[0]: row[1] for row in cur.fetchall()}


def read_protected(conn):
    with conn.cursor() as cur:
        cur.execute("SELECT name FROM protected")
        return {row[0] for row in cur.fetchall()}


def record(conn, resource, action, reason, result):
    log.info(f"{action} {resource.get('name', '-')} ({reason}) → {result}")
    if conn is None:
        return  # 장부가 죽어 있으면 기록도 못 한다 (fail-open 사고의 증폭 요인)
    try:
        with conn.cursor() as cur:
            cur.execute("INSERT INTO actions (mode, resource_id, resource_name, action, reason, result) "
                        "VALUES (%s,%s,%s,%s,%s,%s)",
                        (MODE, resource.get("id"), resource.get("name"), action, reason, result))
            cur.execute("INSERT INTO audit_log (actor, action, target, result, detail) VALUES (%s,%s,%s,%s,%s)",
                        (ME, action, resource.get("name"), result, reason))
    except pymysql.MySQLError:
        pass


# ---------- 판단 ----------
def normalize(vms, volumes):
    res = []
    for v in vms:
        running = v["state"] == "Running"
        res.append({**v, "kind": "vm", "attached": True, "size_gb": 20,
                    "hourly_cost": PRICE.get(v.get("offering"), 70) if running else 6,
                    "idle": v["state"] == "Stopped"})
    for d in volumes:
        res.append({**d, "kind": "disk", "state": "Ready", "hourly_cost": round(d["size_gb"] * 0.3, 2),
                    "idle": not d["attached"]})
    return res


def untouchable(r):
    return r["name"].startswith(ME) or ME.startswith(r["name"]) or r.get("ip") == DB["host"]


def judge_before(res, protected):
    """개선 전: owner 태그 없음 = 주인 없는 자원 → 삭제 후보."""
    return [r for r in res
            if not r["tags"].get("owner") and r["name"] not in protected and not untouchable(r)]


def judge_after(res, protected, idle_min):
    """개선 후: 태그 대신 상태. 오래 방치된 '안 붙은 디스크'만 삭제, 정지 VM 은 승인 대기."""
    delete, approve = [], []
    for r in res:
        if r["name"] in protected or untouchable(r):
            continue
        minutes = idle_min.get(r["id"])
        if minutes is None or minutes < IDLE_MINUTES:
            continue
        (delete if r["kind"] == "disk" else approve).append(r)
    return delete, approve


def breaker_tripped():
    now = time.time()
    RECENT_DELETES[:] = [t for t in RECENT_DELETES if now - t < 60]
    return len(RECENT_DELETES) >= BREAKER_MAX


# ---------- 한 바퀴 ----------
def cycle(cloud):
    vms, volumes = cloud.vms(), cloud.volumes()
    STATS["vms"] = len(vms)
    res = normalize(vms, volumes)

    conn, idle_min = None, {}
    try:
        conn = db_connect()
        idle_min = upsert(conn, res)
        protected = read_protected(conn)
        STATS["protected_ok"] = 1
    except pymysql.MySQLError as e:
        STATS["protected_ok"] = 0
        conn = None
        if MODE == "after":
            STATS["halted"] = 1
            log.error(f"보호 목록을 읽을 수 없음 → 정리 중단 (fail-closed): {e}")
            return
        log.warning(f"보호 목록을 읽을 수 없음 → 빈 목록으로 계속 (fail-open): {e}")
        protected = set()

    STATS["halted"] = 0
    log.info(f"스캔: VM {len(vms)}대, 디스크 {len(volumes)}개, 보호 목록 {len(protected)}개, 모드 {MODE}")

    if MODE == "before":
        for r in judge_before(res, protected):
            try:
                (cloud.delete_vm if r["kind"] == "vm" else cloud.delete_volume)(r)
                STATS["deleted_total"] += 1
                record(conn, r, "delete", "owner 태그 없음", "ok")
            except Exception as e:
                record(conn, r, "delete", "owner 태그 없음", f"error: {str(e)[:60]}")
        return

    delete, approve = judge_after(res, protected, idle_min)
    for r in approve:
        record(conn, r, "candidate", f"정지 {idle_min.get(r['id'])}분, 삭제는 사람 승인", "pending")
    for r in delete:
        if breaker_tripped():
            STATS["breaker"] = 1
            record(conn, r, "halt", f"차단기: 1분 {BREAKER_MAX}건 초과", "stopped")
            break
        try:
            cloud.delete_volume(r)
            RECENT_DELETES.append(time.time())
            STATS["deleted_total"] += 1
            record(conn, r, "delete", f"안 붙은 디스크 {idle_min.get(r['id'])}분 방치", "ok")
        except Exception as e:
            record(conn, r, "delete", "안 붙은 디스크", f"error: {str(e)[:60]}")


def write_metrics():
    lines = [
        f'lg_worker_mode{{mode="{MODE}"}} 1',
        f"lg_worker_halted {STATS['halted']}",
        f"lg_worker_breaker_tripped {STATS['breaker']}",
        f"lg_worker_protected_list_ok {STATS['protected_ok']}",
        f"lg_worker_deleted_total {STATS['deleted_total']}",
        f"lg_worker_cloud_vms {STATS['vms']}",
        f"lg_worker_last_cycle_timestamp_seconds {int(time.time())}",
    ]
    tmp = PROM_FILE + ".tmp"
    try:
        with open(tmp, "w") as f:
            f.write("\n".join(lines) + "\n")
        os.replace(tmp, PROM_FILE)
    except OSError as e:
        log.warning(f"지표 파일을 쓸 수 없음: {e}")


def main():
    cloud = Direct() if MODE == "before" else ViaBroker()
    log.info(f"청소 직원 출근: 모드 {MODE}, 주기 {INTERVAL}초, 방치 기준 {IDLE_MINUTES}분, 장부 {DB['host']}")
    while True:
        try:
            cycle(cloud)
        except Exception as e:
            log.error(f"한 바퀴 실패: {e}")
        write_metrics()
        time.sleep(INTERVAL)


if __name__ == "__main__":
    main()
