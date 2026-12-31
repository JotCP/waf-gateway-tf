# -----------------------------------------------------------------------------
# AWS Infrastructure
# -----------------------------------------------------------------------------

output "aws_region" {
  value = var.aws_region
}

output "vpc_id" {
  value = module.network.vpc_id
}

output "public_subnet_id" {
  value = module.network.public_subnet_id
}

output "private_subnet_id" {
  value = module.network.private_subnet_id
}

# -----------------------------------------------------------------------------
# WAF Instance
# -----------------------------------------------------------------------------

output "waf_public_ip" {
  description = "Public IP of the CloudGuard WAF gateway"
  value       = module.waf.public_ip
}

output "waf_private_ip" {
  value = module.waf.private_ip
}

output "waf_instance_id" {
  value = module.waf.instance_id
}

# -----------------------------------------------------------------------------
# Backend Instance
# -----------------------------------------------------------------------------

output "backend_private_ip" {
  value = module.applications.private_ip
}

output "backend_instance_id" {
  value = module.applications.instance_id
}

# -----------------------------------------------------------------------------
# Infinity Next
# -----------------------------------------------------------------------------

output "waf_profile_id" {
  value = module.waf_config.profile_id
}

output "waf_practice_id" {
  value = module.waf_config.practice_id
}

output "waf_asset_ids" {
  value = module.waf_config.asset_ids
}

# -----------------------------------------------------------------------------
# Applications
# -----------------------------------------------------------------------------

output "enabled_applications" {
  description = "List of enabled application names"
  value       = keys(local.enabled_apps)
}

output "application_urls" {
  description = "URLs for accessing applications through the WAF"
  value = {
    for k, v in local.enabled_apps : k => "http://${v.hostname}"
  }
}

# -----------------------------------------------------------------------------
# Operational
# -----------------------------------------------------------------------------

output "hosts_file_entries" {
  description = "Entries to add to your Windows hosts file"
  value = join("\n", [
    for k, v in local.enabled_apps :
    "${module.waf.public_ip}  ${v.hostname}"
  ])
}

output "ssm_connect_waf" {
  description = "Command to connect to WAF via SSM"
  value       = "aws ssm start-session --target ${module.waf.instance_id} --region ${var.aws_region}"
}

output "ssm_connect_backend" {
  description = "Command to connect to backend via SSM"
  value       = "aws ssm start-session --target ${module.applications.instance_id} --region ${var.aws_region}"
}

output "curl_test_commands" {
  description = "curl commands to test each application (using --resolve, no hosts file needed)"
  value = {
    for k, v in local.enabled_apps : k =>
    "curl.exe --resolve ${v.hostname}:80:${module.waf.public_ip} http://${v.hostname}/"
  }
}

output "genai_api_test" {
  description = "curl command to test GenAI chatbot API"
  value = local.genai_enabled ? "curl.exe --resolve genai.waf.test:80:${module.waf.public_ip} -X POST http://genai.waf.test/api/chat -H \"Content-Type: application/json\" -d \"{\\\"message\\\": \\\"What is a web application firewall?\\\"}\"" : "GenAI is disabled"
}
