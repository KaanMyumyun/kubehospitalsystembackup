resource "terraform_data" "startup_config" {
  input = filesha256("${path.module}/start.sh")
}

resource "aws_instance" "example" {
  ami                         = data.aws_ami.amzn_linux_2023.id
  instance_type               = "t3.small"
  subnet_id                   = aws_subnet.public.id
  vpc_security_group_ids      = [aws_security_group.allow_web.id]
  user_data_replace_on_change = true

  key_name = var.aws_key_pair_name

  user_data = templatefile("start.sh", {
    connection_string = var.connection_string
    noip_email        = var.noip_email
    noip_password     = var.noip_password
    domain_name       = var.domain_name
    certbot_email     = var.certbot_email
  })

  tags = {
    Name = "kubehospitalsystem"
  }

  lifecycle {
    replace_triggered_by = [
      terraform_data.startup_config
    ]
  }
}
