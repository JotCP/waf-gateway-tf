# =============================================================================
# Check Point CloudGuard WAF Lab — Main Orchestration
# =============================================================================
#
# Dependency flow:
# 1. waf_config creates the Docker profile + practice + log trigger (no EC2 needed)
# 2. network creates VPC, subnets, security groups
# 3. waf EC2 uses the profile token from waf_config
# 4. applications EC2 is independent (private subnet)
# 5. waf_config creates web app assets using the backend IP (after EC2 is up)
#
# The waf_config module handles the ordering internally:
# - Profile/practice/trigger are created immediately
# - Assets depend on backend_private_ip being set
# - Publish/enforce runs last

# -----------------------------------------------------------------------------
# Variables for publish/enforce (passed via -var on the CLI)
# -----------------------------------------------------------------------------

variable "publish" {
  description = "Trigger Infinity Next publish operation"
  type        = bool
  default     = false
}

variable "enforce" {
  description = "Trigger Infinity Next enforce operation"
  type        = bool
  default     = false
}

# -----------------------------------------------------------------------------
# Networking
# -----------------------------------------------------------------------------

module "network" {
  source = "./modules/network"

  name_prefix           = local.name_prefix
  vpc_cidr              = var.vpc_cidr
  public_subnet_cidr    = var.public_subnet_cidr
  private_subnet_cidr   = var.private_subnet_cidr
  availability_zone     = local.az
  trusted_cidrs         = var.trusted_cidrs
  enabled_backend_ports = local.backend_ports
  tags                  = local.common_tags
}

# -----------------------------------------------------------------------------
# WAF Configuration (Infinity Next)
# -----------------------------------------------------------------------------

module "waf_config" {
  source = "./modules/waf-config"

  name_prefix        = local.name_prefix
  applications       = var.applications
  backend_private_ip = module.applications.private_ip
  waf_profile_name   = var.waf_profile_name
  waf_default_mode   = var.waf_default_mode
  publish            = var.publish
  enforce            = var.enforce
}

# -----------------------------------------------------------------------------
# WAF EC2 Instance (public subnet)
# -----------------------------------------------------------------------------

module "waf" {
  source = "./modules/waf"

  name_prefix        = local.name_prefix
  subnet_id          = module.network.public_subnet_id
  security_group_id  = module.network.waf_sg_id
  instance_type      = var.waf_instance_type
  volume_size        = var.waf_volume_size
  availability_zone  = local.az
  waf_token          = module.waf_config.profile_token
  tags               = local.common_tags
}

# -----------------------------------------------------------------------------
# Backend Applications EC2 (private subnet)
# -----------------------------------------------------------------------------

module "applications" {
  source = "./modules/applications"

  name_prefix       = local.name_prefix
  subnet_id         = module.network.private_subnet_id
  security_group_id = module.network.backend_sg_id
  instance_type     = var.backend_instance_type
  volume_size       = var.backend_volume_size
  availability_zone = local.az
  applications      = var.applications
  genai_settings    = var.genai_settings
  default_images    = local.default_images
  aws_region        = var.aws_region
  tags              = local.common_tags
}
