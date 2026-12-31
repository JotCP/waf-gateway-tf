output "instance_id" {
  value = aws_instance.waf.id
}

output "public_ip" {
  value = aws_instance.waf.public_ip
}

output "private_ip" {
  value = aws_instance.waf.private_ip
}
