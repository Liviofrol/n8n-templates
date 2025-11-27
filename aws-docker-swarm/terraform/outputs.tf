output "manager_public_ip" {
  description = "Public IP of the manager node (Elastic IP)"
  value       = aws_eip.manager.public_ip
}

output "manager_private_ip" {
  description = "Private IP of the manager node"
  value       = aws_instance.manager.private_ip
}

output "worker_public_ips" {
  description = "Public IPs of the worker nodes"
  value       = aws_instance.worker[*].public_ip
}

output "worker_private_ips" {
  description = "Private IPs of the worker nodes"
  value       = aws_instance.worker[*].private_ip
}

output "ssh_manager" {
  description = "SSH command to connect to manager"
  value       = "ssh -i ~/.ssh/${var.key_name}.pem ec2-user@${aws_eip.manager.public_ip}"
}

output "swarm_init_command" {
  description = "Command to initialize Docker Swarm on manager"
  value       = "docker swarm init --advertise-addr ${aws_instance.manager.private_ip}"
}

output "dns_record" {
  description = "Create an A record pointing to this IP"
  value       = "*.${var.domain} -> ${aws_eip.manager.public_ip}"
}
