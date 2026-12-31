# -----------------------------------------------------------------------------
# Locals
# -----------------------------------------------------------------------------

locals {
  enabled_apps = { for k, v in var.applications : k => v if v.enabled }
}

# -----------------------------------------------------------------------------
# Docker Enforcement Profile
# -----------------------------------------------------------------------------

resource "inext_docker_profile" "lab" {
  name                       = var.waf_profile_name
  max_number_of_agents       = 10
  defined_applications_only  = false
}

# -----------------------------------------------------------------------------
# Web Application Security Practice — Default
# -----------------------------------------------------------------------------

resource "inext_web_app_practice" "default" {
  name       = "${var.name_prefix}-default-practice"
  visibility = "Local"

  ips {
    performance_impact   = "LowOrLower"
    severity_level       = "MediumOrAbove"
    protections_from_year = "2020"
    high_confidence      = "Prevent"
    medium_confidence    = "Detect"
    low_confidence       = "Detect"
  }

  web_attacks {
    minimum_severity = "Medium"

    advanced_setting {
      csrf_protection  = "Disabled"
      open_redirect    = "Disabled"
      error_disclosure = "AccordingToPractice"
      body_size        = 1000000
      url_size         = 32768
      header_size      = 32768
      max_object_depth = 100
    }
  }
}

# -----------------------------------------------------------------------------
# Log Trigger
# -----------------------------------------------------------------------------

resource "inext_log_trigger" "lab" {
  name                             = "${var.name_prefix}-log-trigger"
  verbosity                        = "Extended"
  access_control_allow_events      = true
  access_control_drop_events       = true
  threat_prevention_detect_events  = true
  threat_prevention_prevent_events = true
  web_requests                     = true
  web_url_path                     = true
  web_url_query                    = true
  web_headers                      = true
  web_body                         = true
  response_body                    = true
  response_code                    = true
  log_to_cloud                     = true
  log_to_agent                     = true
  extend_logging                   = true
  extend_logging_min_severity      = "High"
}

# -----------------------------------------------------------------------------
# Web Application Assets — one per enabled application
# -----------------------------------------------------------------------------

resource "inext_web_app_asset" "app" {
  for_each = local.enabled_apps

  name         = "${var.name_prefix}-${each.key}"
  upstream_url = "http://${var.backend_private_ip}:${each.value.backend_port}"
  urls         = ["http://${each.value.hostname}"]
  profiles     = [inext_docker_profile.lab.id]

  practice {
    id        = inext_web_app_practice.default.id
    main_mode = var.waf_default_mode
    triggers  = [inext_log_trigger.lab.id]
  }
}

# -----------------------------------------------------------------------------
# Publish and Enforce
# Only ONE instance allowed per provider. Triggered by variables.
# Must depend on all other resources.
# -----------------------------------------------------------------------------

resource "inext_publish_enforce" "this" {
  publish  = var.publish
  enforce  = var.enforce

  depends_on = [
    inext_docker_profile.lab,
    inext_web_app_practice.default,
    inext_log_trigger.lab,
    inext_web_app_asset.app,
  ]
}
