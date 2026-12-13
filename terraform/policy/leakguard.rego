# LeakGuard 정책 (Conftest). 입력: terraform show -json tfplan
package main

import rego.v1

managed := {"cloudstack_instance", "cloudstack_disk"}

# 만들거나 바꿀 자원만 (지울 자원은 after 가 없다)
planned contains rc if {
	some rc in input.resource_changes
	rc.type in managed
	rc.change.after != null
}

# LG-1 이름표: lg- 로 시작해야 정리 작업자 범위와 비용 집계에 들어간다
deny contains msg if {
	some rc in planned
	not startswith(rc.change.after.name, "lg-")
	msg := sprintf("[LG-1 이름] %s: 이름 %q 가 lg- 로 시작하지 않음 (정리 작업자 범위·비용 집계에서 빠지는 유령 자원)", [rc.address, rc.change.after.name])
}

deny contains msg if {
	some rc in planned
	not rc.change.after.tags.project
	msg := sprintf("[LG-1 태그] %s: project 태그 없음 (어느 프로젝트의 비용인지 알 수 없음)", [rc.address])
}

# LG-2 완전 삭제: expunge 가 없으면 지운 VM 이 휴지통에 남아 비용이 샌다
deny contains msg if {
	some rc in planned
	rc.type == "cloudstack_instance"
	not rc.change.after.expunge == true
	msg := sprintf("[LG-2 완전 삭제] %s: expunge 가 true 가 아님 (지운 VM 이 휴지통에 남아 디스크·IP 비용이 샘)", [rc.address])
}
