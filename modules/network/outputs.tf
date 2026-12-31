output "vpc_id" {
  value = aws_vpc.this.id
}

output "public_subnet_id" {
  value = aws_subnet.public.id
}

output "private_subnet_id" {
  value = aws_subnet.private.id
}

output "waf_sg_id" {
  value = aws_security_group.waf.id
}

output "backend_sg_id" {
  value = aws_security_group.backend.id
}
