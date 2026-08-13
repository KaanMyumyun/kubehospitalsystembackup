data "http" "current_public_ip" {
  url = "https://checkip.amazonaws.com"
}

locals {
  ssh_allowed_cidr = "${chomp(data.http.current_public_ip.response_body)}/32"
}

resource "aws_security_group" "allow_web" {
  name        = "allow_web"
  description = "Allow HTTP HTTPS SSH"
  vpc_id      = aws_vpc.example.id

  tags = {
    Name = "allow-web-sg"
  }
}

resource "aws_vpc_security_group_ingress_rule" "http" {
  security_group_id = aws_security_group.allow_web.id
  cidr_ipv4         = "0.0.0.0/0"
  from_port         = 80
  to_port           = 80
  ip_protocol       = "tcp"
}

resource "aws_vpc_security_group_ingress_rule" "https" {
  security_group_id = aws_security_group.allow_web.id
  cidr_ipv4         = "0.0.0.0/0"
  from_port         = 443
  to_port           = 443
  ip_protocol       = "tcp"
}

resource "aws_vpc_security_group_ingress_rule" "ssh" {
  security_group_id = aws_security_group.allow_web.id
  cidr_ipv4         = local.ssh_allowed_cidr
  from_port         = 22
  to_port           = 22
  ip_protocol       = "tcp"
}

resource "aws_vpc_security_group_egress_rule" "all" {
  security_group_id = aws_security_group.allow_web.id
  cidr_ipv4         = "0.0.0.0/0"
  ip_protocol       = "-1"
}
