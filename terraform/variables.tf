variable "api_url" {
  description = "CloudStack API 엔드포인트"
  type        = string
  default     = "https://dku.kloud.zone/client/api"
}

variable "api_key" {
  description = "API Key. ~/.leakguard.env 의 TF_VAR_api_key 로 받는다"
  type        = string
  sensitive   = true
}

variable "secret_key" {
  description = "Secret Key. ~/.leakguard.env 의 TF_VAR_secret_key 로 받는다"
  type        = string
  sensitive   = true
}

variable "name_prefix" {
  description = "학번. VM 이름 끝에 붙인다 (예: lg-app-1-학번)"
  type        = string
}

variable "shared_network_id" {
  description = "붙일 Shared Network 의 ID (콘솔 Network > Guest Networks)"
  type        = string
}

variable "vm_password" {
  description = "ubuntu 계정 비밀번호 (학교 템플릿 기본값. 4단계에서 비밀번호 접속을 끈다)"
  type        = string
  default     = "ubuntu"
}

variable "extra_ssh_authorized_keys" {
  description = "cloud-init으로 ubuntu 계정에 넣을 공개키 목록 (~/.ssh/id_ed25519.pub 내용)"
  type        = list(string)
  default     = []
}

variable "enable_max" {
  description = "최대 버전(mon-1, attacker-1, k6-1)까지 만들지"
  type        = bool
  default     = true
}

variable "app_count" {
  description = "app 서버 대수"
  type        = number
  default     = 2
}

variable "security_mode" {
  description = "before = 개선 전, after = 개선 후"
  type        = string
  default     = "before"

  validation {
    condition     = contains(["before", "after"], var.security_mode)
    error_message = "security_mode 는 before 또는 after 만 됩니다."
  }
}
