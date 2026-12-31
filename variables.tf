# -----------------------------------------------------------------------------
# Project
# -----------------------------------------------------------------------------

variable "project_name" {
  description = "Project name used for resource naming and tagging"
  type        = string
  default     = "aws-waf-lab"

  validation {
    condition     = can(regex("^[a-z0-9-]+$", var.project_name))
    error_message = "Project name must contain only lowercase letters, numbers, and hyphens."
  }
}

variable "environment" {
  description = "Environment name (e.g., lab, demo, test)"
  type        = string
  default     = "lab"
}

# -----------------------------------------------------------------------------
# AWS
# -----------------------------------------------------------------------------

variable "aws_region" {
  description = "AWS region for deployment"
  type        = string
  default     = "eu-west-3"
}

variable "aws_profile" {
  description = "AWS CLI profile name (leave null to use default credentials)"
  type        = string
  default     = null
}

variable "availability_zone" {
  description = "Availability Zone for all resources (e.g., eu-west-3a)"
  type        = string
  default     = ""
}

# -----------------------------------------------------------------------------
# Networking
# -----------------------------------------------------------------------------

variable "vpc_cidr" {
  description = "CIDR block for the VPC"
  type        = string
  default     = "10.100.0.0/16"
}

variable "public_subnet_cidr" {
  description = "CIDR block for the public subnet (WAF)"
  type        = string
  default     = "10.100.1.0/24"
}

variable "private_subnet_cidr" {
  description = "CIDR block for the private subnet (backend)"
  type        = string
  default     = "10.100.2.0/24"
}

variable "trusted_cidrs" {
  description = "List of trusted client CIDRs allowed to access the WAF (REQUIRED - set your public IP)"
  type        = list(string)

  validation {
    condition     = length(var.trusted_cidrs) > 0
    error_message = "At least one trusted CIDR must be specified. Use your public IP with /32."
  }
}

# -----------------------------------------------------------------------------
# EC2 — WAF
# -----------------------------------------------------------------------------

variable "waf_instance_type" {
  description = "EC2 instance type for the WAF gateway"
  type        = string
  default     = "t3.small"
}

variable "waf_volume_size" {
  description = "EBS volume size in GB for the WAF instance"
  type        = number
  default     = 20
}

# -----------------------------------------------------------------------------
# EC2 — Backend
# -----------------------------------------------------------------------------

variable "backend_instance_type" {
  description = "EC2 instance type for the backend application server"
  type        = string
  default     = "t3.large"
}

variable "backend_volume_size" {
  description = "EBS volume size in GB for the backend instance"
  type        = number
  default     = 30
}

# -----------------------------------------------------------------------------
# Check Point Infinity Next
# -----------------------------------------------------------------------------

variable "inext_region" {
  description = "Infinity Portal region (eu, us, in, au, ae, ca)"
  type        = string
  default     = "eu"

  validation {
    condition     = contains(["eu", "us", "in", "au", "ae", "ca"], var.inext_region)
    error_message = "Infinity Next region must be one of: eu, us, in, au, ae, ca."
  }
}

variable "waf_profile_name" {
  description = "Name for the CloudGuard WAF Docker enforcement profile"
  type        = string
  default     = "aws-waf-lab-profile"
}

variable "waf_default_mode" {
  description = "Default WAF protection mode: Learn (detect only) or Prevent"
  type        = string
  default     = "Learn"

  validation {
    condition     = contains(["Learn", "Prevent"], var.waf_default_mode)
    error_message = "WAF mode must be Learn or Prevent."
  }
}

# -----------------------------------------------------------------------------
# Applications (defined in applications.auto.tfvars)
# -----------------------------------------------------------------------------

variable "applications" {
  description = "Map of applications to deploy and protect"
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
  default = {}

  validation {
    condition = alltrue([
      for k, v in var.applications : v.backend_port >= 1 && v.backend_port <= 65535
    ])
    error_message = "All backend ports must be between 1 and 65535."
  }
}

variable "genai_settings" {
  description = "GenAI-specific settings for the chatbot and SLM"
  type = object({
    model              = optional(string, "smollm2:360m")
    streaming          = optional(bool, false)
    context_length     = optional(number, 2048)
    retain_model_cache = optional(bool, false)
    request_timeout    = optional(number, 120)
    cpu_limit          = optional(string, "2.0")
    memory_limit       = optional(string, "2g")
  })
  default = {}
}

# -----------------------------------------------------------------------------
# Future HTTPS (Phase 2 — not implemented)
# -----------------------------------------------------------------------------

variable "enable_https" {
  description = "FUTURE: Enable HTTPS on the WAF (Phase 2 — not yet implemented)"
  type        = bool
  default     = false

  validation {
    condition     = var.enable_https == false
    error_message = "HTTPS is not yet implemented (Phase 2). Keep enable_https = false."
  }
}

variable "enable_http_redirect" {
  description = "FUTURE: Redirect HTTP to HTTPS (Phase 2 — not yet implemented)"
  type        = bool
  default     = false

  validation {
    condition     = var.enable_http_redirect == false
    error_message = "HTTP redirect is not yet implemented (Phase 2). Keep enable_http_redirect = false."
  }
}

variable "enable_backend_tls" {
  description = "FUTURE: Enable TLS between WAF and backend (Phase 2 — not yet implemented)"
  type        = bool
  default     = false

  validation {
    condition     = var.enable_backend_tls == false
    error_message = "Backend TLS is not yet implemented (Phase 2). Keep enable_backend_tls = false."
  }
}

variable "lab_domain" {
  description = "Base domain for lab applications"
  type        = string
  default     = "waf.test"
}

# -----------------------------------------------------------------------------
# Tags
# -----------------------------------------------------------------------------

variable "extra_tags" {
  description = "Additional tags to apply to all resources"
  type        = map(string)
  default     = {}
}
