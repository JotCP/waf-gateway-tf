locals {
  name_prefix = var.project_name

  az = var.availability_zone != "" ? var.availability_zone : "${var.aws_region}a"

  enabled_apps = {
    for k, v in var.applications : k => v if v.enabled
  }

  genai_enabled = try(var.applications["genai"].enabled, false)

  # Unique backend ports validation
  backend_ports = [for k, v in local.enabled_apps : v.backend_port]
  hostnames     = [for k, v in local.enabled_apps : v.hostname]

  common_tags = merge(
    {
      Project     = var.project_name
      Environment = var.environment
    },
    var.extra_tags
  )

  # Docker image defaults per application type
  default_images = {
    juiceshop = "bkimminich/juice-shop:latest"
    dvwa      = "vulnerables/web-dvwa:latest"
    nginx     = "nginx:stable-alpine"
    wordpress = "wordpress:6-apache"
    genai     = "genai-chatbot:latest"
  }
}
