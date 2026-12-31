variable "name_prefix" {
  description = "Prefix for resource names"
  type        = string
}

variable "vpc_cidr" {
  type = string
}

variable "public_subnet_cidr" {
  type = string
}

variable "private_subnet_cidr" {
  type = string
}

variable "availability_zone" {
  type = string
}

variable "trusted_cidrs" {
  description = "CIDRs allowed to access the WAF"
  type        = list(string)
}

variable "enabled_backend_ports" {
  description = "List of backend ports that need security group rules"
  type        = list(number)
  default     = []
}

variable "tags" {
  type    = map(string)
  default = {}
}
