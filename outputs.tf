output "instance_ip" {
  value = aws_instance.example.public_ip
}

output "ssh_command" {
  value = "ssh -i ec2-key.pem ec2-user@${aws_instance.example.public_ip}"
}

output "app_url" {
  value = "http://${var.domain_name}"
}

output "app_url_https_if_certificate_ready" {
  value = "https://${var.domain_name}"
}

output "script_running_live" {
  value = "sudo tail -f /var/log/cloud-init-output.log"
}
