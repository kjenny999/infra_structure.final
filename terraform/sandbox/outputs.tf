output "attacker_ip" {
  value = try(module.attacker.ips[0], null)
}

output "k6_ip" {
  value = try(module.k6.ips[0], null)
}

output "decoy_disk_id" {
  description = "미끼 디스크 ID (청소 직원이 찾아야 할 대상)"
  value       = cloudstack_disk.decoy.id
}
