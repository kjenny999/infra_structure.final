"""S4 공격 대본 (연극). 내 프로젝트의 lg- 자원에만 쓴다.
환경변수: CS_ENDPOINT, CS_API_KEY, CS_SECRET_KEY (유출됐다고 가정한 키), NETWORK_ID, SUFFIX(학번)
사용법: attack.py recon | miner | untag | cleanup"""
import os
import sys

from cs import CloudStack

cs = CloudStack(endpoint=os.environ["CS_ENDPOINT"], key=os.environ["CS_API_KEY"],
                secret=os.environ["CS_SECRET_KEY"])
SUFFIX = os.environ["SUFFIX"]


def lg_vms():
    return [v for v in cs.listVirtualMachines(listall=True).get("virtualmachine", [])
            if v["name"].startswith("lg-")]


step = sys.argv[1]
if step == "recon":
    vms = lg_vms()
    print(f"[recon] lg- VM {len(vms)}대")
    for v in sorted(vms, key=lambda x: x["name"]):
        tags = {t["key"]: t["value"] for t in v.get("tags", [])}
        print(f"  {v['name']:34} {v['state']:8} owner={tags.get('owner', '-')}")

elif step == "miner":
    off = cs.listServiceOfferings(name="Small")["serviceoffering"][0]["id"]
    tpl = next(t["id"] for t in cs.listTemplates(templatefilter="featured")["template"]
               if t["name"] == "Ubuntu_24.04")
    zone = cs.listZones(name="DKU")["zone"][0]["id"]
    for i in (1, 2):
        name = f"lg-miner-{i}-{SUFFIX}"
        vm = cs.deployVirtualMachine(serviceofferingid=off, templateid=tpl, zoneid=zone,
                                     networkids=os.environ["NETWORK_ID"], name=name,
                                     displayname=name, startvm=False, fetch_result=True)["virtualmachine"]
        cs.createTags(resourceids=vm["id"], resourcetype="UserVm",
                      tags=[{"key": "owner", "value": "team-ml"}], fetch_result=True)
        cs.startVirtualMachine(id=vm["id"], fetch_result=True)
        print(f"[miner] {name} 생성 (가짜 owner=team-ml)")

elif step == "untag":
    for v in lg_vms():
        if v["name"].startswith("lg-app-"):
            cs.deleteTags(resourceids=v["id"], resourcetype="UserVm",
                          tags=[{"key": "owner"}], fetch_result=True)
            print(f"[untag] {v['name']} owner 태그 삭제")

elif step == "cleanup":
    for v in lg_vms():
        if v["name"].startswith("lg-miner-"):
            cs.destroyVirtualMachine(id=v["id"], expunge=True, fetch_result=True)
            print(f"[cleanup] {v['name']} 삭제")
