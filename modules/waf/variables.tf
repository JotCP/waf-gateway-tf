variable "name_prefix" {
  type = string
}

variable "subnet_id" {
  type = string
}

variable "security_group_id" {
  type = string
}

variable "instance_type" {
  type    = string
  default = "t3.small"
}

variable "volume_size" {
  type    = number
  default = 20
}

variable "availability_zone" {
  type = string
}

variable "waf_token" {
  description = "CloudGuard WAF Docker profile authentication token"
  type        = string
  sensitive   = true
}

variable "tags" {
  type    = map(string)
  default = {}
}
