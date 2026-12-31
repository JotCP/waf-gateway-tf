output "instance_id" {
  value = aws_instance.backend.id
}

output "private_ip" {
  value = aws_instance.backend.private_ip
}

output "enabled_apps" {
  value = local.enabled_apps
}

output "compose_hash" {
  value = local.compose_hash
}
