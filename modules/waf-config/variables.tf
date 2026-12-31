variable "name_prefix" {
  type = string
}

variable "applications" {
  description = "Map of enabled applications to create WAF assets for"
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

variable "backend_private_ip" {
  description = "Private IP of the backend EC2 instance"
  type        = string
}

variable "waf_profile_name" {
  description = "Name for the Docker enforcement profile"
  type        = string
}

variable "waf_default_mode" {
  description = "Default WAF mode: Learn or Prevent"
  type        = string
  default     = "Learn"
}

variable "publish" {
  description = "Trigger publish operation"
  type        = bool
  default     = false
}

variable "enforce" {
  description = "Trigger enforce operation"
  type        = bool
  default     = false
}
