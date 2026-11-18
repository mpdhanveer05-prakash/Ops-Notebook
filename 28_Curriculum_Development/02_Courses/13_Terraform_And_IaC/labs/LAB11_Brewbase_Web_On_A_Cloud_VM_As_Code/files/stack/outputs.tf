output "public_ip" {
  description = "Public IPv4 address of the VM (billable while it exists)."
  value       = aws_instance.web.public_ip
}

output "url" {
  value = "http://${aws_instance.web.public_ip}/"
}

output "instance_id" {
  description = "Use with: aws ssm start-session --target <id>"
  value       = aws_instance.web.id
}
