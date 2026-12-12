output "lb_ip" {
  description = "정문 (유일한 공개 지점)"
  value       = module.lb.ips[0]
}

output "app_ips" {
  value = module.app.ips
}

output "db_primary_ip" {
  value = module.db_primary.ips[0]
}

output "db_replica_ip" {
  value = module.db_replica.ips[0]
}

output "worker_ip" {
  value = module.worker.ips[0]
}

output "broker_ip" {
  value = module.broker.ips[0]
}

output "mon_ip" {
  description = "최대 버전일 때만 값이 있다"
  value       = try(module.monitor.ips[0], null)
}

output "infra_vm_names" {
  description = "서비스 인프라 VM 이름 목록. 5단계 broker 거부 목록에 쓴다"
  value = concat(
    module.lb.names,
    module.app.names,
    module.db_primary.names,
    module.db_replica.names,
    module.worker.names,
    module.broker.names,
    module.monitor.names,
  )
}
