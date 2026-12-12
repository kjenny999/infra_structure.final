variable "instance_count" {
  description = "이 틀로 찍어 낼 서버 대수"
  type        = number
  default     = 1
}

variable "index_offset" {
  description = "이름 번호를 몇부터 시작할지 (0이면 1번부터, 1이면 2번부터)"
  type        = number
  default     = 0
}

variable "role" {
  description = "서버 역할. 이름에 들어간다 (예: app → lg-app-1-학번)"
  type        = string
}

variable "name_prefix" { type = string }
variable "network_id" { type = string }
variable "zone" { type = string }
variable "template_id" { type = string }
variable "offering_id" { type = string }

variable "root_disk_size" {
  type    = number
  default = 20
}

variable "user_data" { type = string }

variable "tags" {
  description = "자원에 붙일 태그 (owner, team, env)"
  type        = map(string)
  default     = {}
}
