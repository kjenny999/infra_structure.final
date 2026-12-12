# 시험용 놀이터(sandbox). 본 단지와 State 를 따로 쓴다 (9주차: 환경은 디렉터리와 State 로 나눈다).
# 공격자 역할, 부하 발생기, 미끼 자원만 둔다.

locals {
  common_packages = ["curl", "ufw", "prometheus-node-exporter"]

  user_data = {
    for role, pkgs in {
      attacker = ["python3-venv", "python3-pip"] # 공격 시나리오 스크립트(attack.py) 실행용
      k6       = []                              # k6 는 6단계에서 공식 저장소로 설치한다
      } : role => templatefile("${path.module}/../templates/base.tftpl", {
        role                      = role
        packages                  = concat(local.common_packages, pkgs)
        vm_password               = var.vm_password
        extra_ssh_authorized_keys = var.extra_ssh_authorized_keys
    })
  }

  tags_owned = {
    project = "leakguard"
    team    = "platform"
    env     = "sandbox"
    owner   = "team-platform"
  }
}

# 훈련용 도둑 (최대 버전일 때만)
module "attacker" {
  source = "../modules/app"

  instance_count = var.enable_max ? 1 : 0
  role           = "attacker"
  name_prefix    = var.name_prefix
  network_id     = var.shared_network_id
  zone           = data.cloudstack_zone.dku.name
  template_id    = data.cloudstack_template.ubuntu.id
  offering_id    = data.cloudstack_service_offering.small.id
  user_data      = local.user_data["attacker"]
  tags           = local.tags_owned
}

# 가짜 손님 보내는 곳 (최대 버전일 때만)
module "k6" {
  source = "../modules/app"

  instance_count = var.enable_max ? 1 : 0
  role           = "k6"
  name_prefix    = var.name_prefix
  network_id     = var.shared_network_id
  zone           = data.cloudstack_zone.dku.name
  template_id    = data.cloudstack_template.ubuntu.id
  offering_id    = data.cloudstack_service_offering.small.id
  user_data      = local.user_data["k6"]
  tags           = local.tags_owned
}

# 미끼 디스크: 어떤 VM 에도 붙이지 않은 5GB 디스크 = 방치된 자원.
# owner 태그가 없어서, 청소 직원이 "치워야 할 짐"으로 찾아내는지 보는 용도다.
resource "cloudstack_disk" "decoy" {
  name          = "lg-decoy-disk-${var.name_prefix}"
  disk_offering = "Small"
  zone          = data.cloudstack_zone.dku.name

  tags = {
    project = "leakguard"
    env     = "sandbox"
  }
}
