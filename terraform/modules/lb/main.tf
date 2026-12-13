# 9주차 w9-modules/modules/web 과 같은 구조. 역할만 바꿔 여러 번 쓴다.
terraform {
  required_version = ">= 1.6.0"
  required_providers {
    cloudstack = {
      source  = "cloudstack/cloudstack"
      version = "~> 0.5.0"
    }
  }
}

resource "cloudstack_instance" "this" {
  count = var.instance_count

  name             = "lg-${var.role}-${count.index + 1 + var.index_offset}-${var.name_prefix}"
  display_name     = "lg-${var.role}-${count.index + 1 + var.index_offset}-${var.name_prefix}"
  service_offering = var.offering_id
  network_id       = var.network_id
  template         = var.template_id
  zone             = var.zone
  root_disk_size   = var.root_disk_size
  expunge          = true
  user_data        = var.user_data
  tags             = var.tags
}
