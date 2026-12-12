# 루트 모듈은 모듈을 호출하는 일만 한다 (9주차 w9-modules 구조).
# 조회한 값(zone·template·offering)은 모듈에 입력으로 넘긴다.

locals {
  # 모든 서버에 공통으로 설치하는 패키지
  common_packages = ["curl", "ufw", "prometheus-node-exporter"]

  # 역할별 추가 패키지 (설치만 하고, 설정은 4단계에서 한다)
  role_packages = {
    lb     = ["nginx"]
    app    = ["python3-venv", "python3-pip"]
    db     = ["mariadb-server", "keepalived"]
    worker = ["python3-venv", "python3-pip"]
    broker = ["python3-venv", "python3-pip"]
    mon    = ["prometheus"]
  }

  # 역할별 cloud-init (base.tftpl 하나를 같이 쓴다)
  user_data = {
    for role, pkgs in local.role_packages : role => templatefile("${path.module}/templates/base.tftpl", {
      role                      = role
      packages                  = concat(local.common_packages, pkgs)
      vm_password               = var.vm_password
      extra_ssh_authorized_keys = var.extra_ssh_authorized_keys
    })
  }

  # 태그: 공용 인프라(lb, db)는 owner 없음 → 보호 목록에만 의지한다 (S1 조건 ③)
  tags_shared = {
    project = "leakguard"
    team    = "platform"
    env     = "prod"
  }
  tags_app   = merge(local.tags_shared, { owner = "team-dashboard" })
  tags_owned = merge(local.tags_shared, { owner = "team-platform" })
}

module "lb" {
  source = "./modules/lb"

  instance_count = 1
  role           = "lb"
  name_prefix    = var.name_prefix
  network_id     = var.shared_network_id
  zone           = data.cloudstack_zone.dku.name
  template_id    = data.cloudstack_template.ubuntu.id
  offering_id    = data.cloudstack_service_offering.small.id
  user_data      = local.user_data["lb"]
  tags           = local.tags_shared
}

module "app" {
  source = "./modules/app"

  instance_count = var.app_count
  role           = "app"
  name_prefix    = var.name_prefix
  network_id     = var.shared_network_id
  zone           = data.cloudstack_zone.dku.name
  template_id    = data.cloudstack_template.ubuntu.id
  offering_id    = data.cloudstack_service_offering.small.id
  user_data      = local.user_data["app"]
  tags           = local.tags_app
}

# DB 두 대는 크기가 달라서 같은 틀을 두 번 부른다.
module "db_primary" {
  source = "./modules/database"

  instance_count = 1
  index_offset   = 0 # lg-db-1
  role           = "db"
  name_prefix    = var.name_prefix
  network_id     = var.shared_network_id
  zone           = data.cloudstack_zone.dku.name
  template_id    = data.cloudstack_template.ubuntu.id
  offering_id    = data.cloudstack_service_offering.medium.id
  user_data      = local.user_data["db"]
  tags           = local.tags_shared
}

module "db_replica" {
  source = "./modules/database"

  instance_count = 1
  index_offset   = 1 # lg-db-2
  role           = "db"
  name_prefix    = var.name_prefix
  network_id     = var.shared_network_id
  zone           = data.cloudstack_zone.dku.name
  template_id    = data.cloudstack_template.ubuntu.id
  offering_id    = data.cloudstack_service_offering.small.id
  user_data      = local.user_data["db"]
  tags           = local.tags_shared
}

module "worker" {
  source = "./modules/worker"

  instance_count = 1
  role           = "worker"
  name_prefix    = var.name_prefix
  network_id     = var.shared_network_id
  zone           = data.cloudstack_zone.dku.name
  template_id    = data.cloudstack_template.ubuntu.id
  offering_id    = data.cloudstack_service_offering.small.id
  user_data      = local.user_data["worker"]
  tags           = local.tags_owned
}

module "broker" {
  source = "./modules/broker"

  instance_count = 1
  role           = "broker"
  name_prefix    = var.name_prefix
  network_id     = var.shared_network_id
  zone           = data.cloudstack_zone.dku.name
  template_id    = data.cloudstack_template.ubuntu.id
  offering_id    = data.cloudstack_service_offering.small.id
  user_data      = local.user_data["broker"]
  tags           = local.tags_owned
}

# 최대 버전일 때만 만든다
module "monitor" {
  source = "./modules/monitor"

  instance_count = var.enable_max ? 1 : 0
  role           = "mon"
  name_prefix    = var.name_prefix
  network_id     = var.shared_network_id
  zone           = data.cloudstack_zone.dku.name
  template_id    = data.cloudstack_template.ubuntu.id
  offering_id    = data.cloudstack_service_offering.small.id
  user_data      = local.user_data["mon"]
  tags           = local.tags_owned
}
