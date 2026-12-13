"""LeakGuard 열쇠 경비실(broker).

클라우드 키는 여기에만 있다. 청소 직원(worker)의 요청 중 허용 목록에 있는 것만 대신 실행한다.
- 7주차 B2 최소 권한: allowlist.yaml 에 없는 동작은 403
- 7주차 B3 최소 시간: 토큰 15분
- 7주차 E 감사 로그: 모든 요청을 /var/log/leakguard/audit.jsonl 에 기록
"""
import json
import os
import secrets
import time
from datetime import datetime, timezone

import yaml
from cs import CloudStack, CloudStackException
from flask import Flask, Response, jsonify, request
from prometheus_client import CONTENT_TYPE_LATEST, Counter, generate_latest

CS = CloudStack(
    endpoint=os.environ["CS_ENDPOINT"],
    key=os.environ["CS_API_KEY"],
    secret=os.environ["CS_SECRET_KEY"],
)
CLIENT_SECRET = os.environ["WORKER_CLIENT_SECRET"]
TOKEN_TTL = int(os.environ.get("TOKEN_TTL", "900"))
with open(os.environ.get("POLICY_FILE", "/opt/leakguard/broker/allowlist.yaml")) as f:
    POLICY = yaml.safe_load(f)
DENY = set(POLICY.get("deny_vm_names") or [])
AUDIT_FILE = os.environ.get("AUDIT_FILE", "/var/log/leakguard/audit.jsonl")
TOKENS = {}  # 토큰 -> 만료 시각

app = Flask(__name__)
REQUESTS = Counter("lg_broker_requests_total", "broker 요청", ["action", "result"])
# 시계열을 0 으로 미리 만든다: 처음 생긴 시계열의 첫 증가분은 increase() 가 세지 못하기 때문
for _a in ("token", "list_vms", "list_volumes", "stop_vm", "delete_volume", "not_in_allowlist"):
    for _r in ("200", "401", "403", "502"):
        REQUESTS.labels(_a, _r)


def audit(action, target, result, detail=""):
    rec = {
        "at": datetime.now(timezone.utc).isoformat(timespec="seconds"),
        "client": request.remote_addr,
        "action": action,
        "target": target,
        "result": result,
        "detail": detail,
    }
    with open(AUDIT_FILE, "a") as f:
        f.write(json.dumps(rec, ensure_ascii=False) + "\n")
    REQUESTS.labels(action, str(result)).inc()


def refuse(action, target, code, why):
    audit(action, target, code, why)
    return jsonify(error=why, action=action), code


def authed():
    token = request.headers.get("Authorization", "").removeprefix("Bearer ").strip()
    expires = TOKENS.get(token)
    return expires is not None and expires > time.time()


def tags_of(item):
    return {t["key"]: t["value"] for t in item.get("tags", [])}


def lg_vms():
    out = []
    for v in CS.listVirtualMachines(listall=True).get("virtualmachine", []):
        if not v["name"].startswith("lg-"):
            continue
        nic = (v.get("nic") or [{}])[0]
        out.append({
            "id": v["id"], "name": v["name"], "state": v["state"],
            "offering": v.get("serviceofferingname"), "ip": nic.get("ipaddress"),
            "tags": tags_of(v),
        })
    return out


def lg_volumes():
    out = []
    for v in CS.listVolumes(listall=True).get("volume", []):
        if not v["name"].startswith("lg-") or v.get("type") != "DATADISK":
            continue
        out.append({
            "id": v["id"], "name": v["name"], "type": v["type"],
            "size_gb": int(v.get("size", 0)) // (1024 ** 3),
            "attached": bool(v.get("virtualmachineid")), "tags": tags_of(v),
        })
    return out


@app.errorhandler(CloudStackException)
def cloud_error(e):
    audit(request.path, "-", 502, str(e)[:120])
    return jsonify(error="cloud_api_error", detail=str(e)[:120]), 502


@app.post("/token")
def token():
    if not secrets.compare_digest(request.headers.get("X-Client-Secret", ""), CLIENT_SECRET):
        return refuse("token", "-", 401, "bad client secret")
    tok = secrets.token_urlsafe(24)
    TOKENS[tok] = time.time() + TOKEN_TTL
    audit("token", "-", 200, f"ttl={TOKEN_TTL}s")
    return jsonify(token=tok, expires_in=TOKEN_TTL)


@app.get("/vms")
def vms():
    if not authed():
        return refuse("list_vms", "-", 401, "token missing or expired")
    data = lg_vms()
    audit("list_vms", "-", 200, f"{len(data)} vms")
    return jsonify(vms=data)


@app.get("/volumes")
def volumes():
    if not authed():
        return refuse("list_volumes", "-", 401, "token missing or expired")
    data = lg_volumes()
    audit("list_volumes", "-", 200, f"{len(data)} volumes")
    return jsonify(volumes=data)


@app.post("/vm/stop")
def vm_stop():
    if not authed():
        return refuse("stop_vm", "-", 401, "token missing or expired")
    vid = (request.get_json(silent=True) or {}).get("id", "")
    vm = next((v for v in lg_vms() if v["id"] == vid), None)
    if vm is None:
        return refuse("stop_vm", vid or "-", 403, "not a lg- vm")
    if vm["name"] in DENY:
        return refuse("stop_vm", vm["name"], 403, "service infra vm (deny list)")
    CS.stopVirtualMachine(id=vid, fetch_result=True)
    audit("stop_vm", vm["name"], 200)
    return jsonify(ok=True, stopped=vm["name"])


@app.post("/volume/delete")
def volume_delete():
    if not authed():
        return refuse("delete_volume", "-", 401, "token missing or expired")
    vid = (request.get_json(silent=True) or {}).get("id", "")
    vol = next((v for v in lg_volumes() if v["id"] == vid), None)
    if vol is None or vol["attached"]:
        return refuse("delete_volume", vid or "-", 403, "only detached lg- data disks")
    CS.deleteVolume(id=vid)
    audit("delete_volume", vol["name"], 200)
    return jsonify(ok=True, deleted=vol["name"])


@app.get("/healthz")
def healthz():
    return "ok\n"


@app.get("/metrics")
def metrics():
    return Response(generate_latest(), mimetype=CONTENT_TYPE_LATEST)


@app.route("/<path:anything>", methods=["GET", "POST", "PUT", "PATCH", "DELETE"])
def everything_else(anything):
    """허용 목록에 없는 모든 요청: 토큰이 있으면 403(금지), 없으면 401."""
    code = 403 if authed() else 401
    return refuse("not_in_allowlist", anything, code, "not in allowlist")
