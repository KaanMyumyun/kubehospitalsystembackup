variable "connection_string" {
  sensitive = true
}
variable "noip_email" {
  sensitive = true
}
variable "noip_password" {
  sensitive = true
}
variable "domain_name" {}
variable "certbot_email" {}

variable "aws_region" {
  description = "AWS region where the infrastructure is deployed."
  type        = string
  default     = "eu-north-1"
}

variable "aws_availability_zone" {
  description = "Availability zone for the public subnet."
  type        = string
  default     = "eu-north-1b"
}

variable "aws_key_pair_name" {
  description = "Existing AWS EC2 key pair name attached to the instance."
  type        = string
  default     = "ec2-key"
}
