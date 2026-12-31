output "profile_id" {
  value = inext_docker_profile.lab.id
}

output "profile_token" {
  description = "Authentication token for WAF agent registration"
  value       = inext_docker_profile.lab.authentication_token
  sensitive   = true
}

output "practice_id" {
  value = inext_web_app_practice.default.id
}

output "asset_ids" {
  value = { for k, v in inext_web_app_asset.app : k => v.id }
}

output "log_trigger_id" {
  value = inext_log_trigger.lab.id
}
