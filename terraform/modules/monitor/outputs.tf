output "ips" {
  description = "찍어 낸 서버들의 사설 IP"
  value       = cloudstack_instance.this[*].ip_address
}

output "names" {
  description = "찍어 낸 서버들의 이름"
  value       = cloudstack_instance.this[*].name
}

output "ids" {
  description = "찍어 낸 서버들의 ID"
  value       = cloudstack_instance.this[*].id
}
