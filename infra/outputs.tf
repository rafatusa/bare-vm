output "public_ip" {
  description = "Stable public IP (Elastic IP) of the VM — used by the configure and verify stages."
  value       = aws_eip.web.public_ip
}

output "instance_id" {
  description = "EC2 instance id."
  value       = aws_instance.web.id
}

output "ssh_user" {
  description = "Login user for the provisioned image family (Ubuntu)."
  value       = "ubuntu"
}
