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
  default = "t3.large"
}

variable "volume_size" {
  type    = number
  default = 30
}

variable "availability_zone" {
  type = string
}

variable "applications" {
  description = "Map of enabled applications"
  type = map(object({
    enabled        = bool
    hostname       = string
    container_port = number
    backend_port   = number
    image          = optional(string, "")
    protocol       = optional(string, "http")
    waf_policy     = optional(string, "default")
    env_vars       = optional(map(string), {})
  }))
}

variable "genai_settings" {
  type = object({
    model              = optional(string, "smollm2:360m")
    streaming          = optional(bool, false)
    context_length     = optional(number, 2048)
    retain_model_cache = optional(bool, false)
    request_timeout    = optional(number, 120)
    cpu_limit          = optional(string, "2.0")
    memory_limit       = optional(string, "2g")
  })
}

variable "default_images" {
  description = "Default Docker images per application type"
  type        = map(string)
}

variable "aws_region" {
  description = "AWS region for SSM commands"
  type        = string
}

variable "tags" {
  type    = map(string)
  default = {}
}
