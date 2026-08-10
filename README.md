# Kubernetes Hospital System Infrastructure

This project provisions AWS infrastructure with Terraform and bootstraps a lightweight Kubernetes cluster using k3s for the Hospital System application.

Terraform creates the EC2 host and networking. The EC2 user data script installs k3s, configures No-IP dynamic DNS, creates Kubernetes resources, and exposes the application through Traefik ingress with cert-manager TLS certificates.

## Architecture

```text
Internet
   |
   v
Traefik Ingress on k3s
   |-- /      -> hospital-frontend
   |-- /api   -> hospital-backend
   |-- legacy API paths -> hospital-backend

k3s Cluster
   |-- hospital-backend deployment
   |-- hospital-frontend deployment
   |-- hospital-secrets Kubernetes secret
   |-- cert-manager ClusterIssuer
```

## Features

- AWS infrastructure as code with Terraform
- Amazon Linux 2023 EC2 instance
- Public subnet, internet gateway, route table, and security group
- k3s Kubernetes installation
- Hospital backend and frontend deployments
- Kubernetes secret for the application connection string
- Traefik ingress routing
- HTTPS certificates with cert-manager and Let's Encrypt
- Dynamic DNS updates with No-IP
- Frontend fallback image:
  - starts with `kstkaan/hospital-frontend:pr1-http`
  - switches to `kstkaan/hospital-frontend:pr1` when the Kubernetes TLS certificate is ready

## AWS Resources Created

- VPC
- Public subnet
- Internet gateway
- Route table
- Route table association
- Security group
- EC2 instance

## Requirements

Install and configure:

```bash
terraform
aws
```

You also need:

- AWS credentials configured locally
- An existing AWS EC2 key pair named `ec2-key`
- The matching private key kept locally as `ec2-key.pem`
- A No-IP account and domain
- Docker images:
  - `kstkaan/hospital-backend`
  - `kstkaan/hospital-frontend`

## Project Structure

```text
.
|-- main.tf
|-- data.tf
|-- network.tf
|-- security.tf
|-- compute.tf
|-- outputs.tf
|-- variables.tf
|-- start.sh
|-- .terraform.lock.hcl
|-- .gitignore
|-- LICENSE
`-- README.md
```

## Required Variables

Create a local `terraform.tfvars` file. Do not commit it.

```hcl
connection_string = "your-database-connection-string"

noip_email    = "your-noip-email"
noip_password = "your-noip-password"

domain_name   = "your-domain.example.com"
certbot_email = "your-email@example.com"
```

## Deployment

Initialize Terraform:

```bash
terraform init
```

Preview changes:

```bash
terraform plan
```

Apply the infrastructure:

```bash
terraform apply
```

Watch cloud-init while the instance is bootstrapping:

```bash
terraform output script_running_live
```

## Outputs

Useful outputs include:

```text
instance_ip
ssh_command
app_url
app_url_https_if_certificate_ready
script_running_live
```

## Access

The application is exposed through the configured domain:

```text
http://your-domain.example.com
https://your-domain.example.com
```

Terraform prints `app_url` as the HTTP-safe URL and
`app_url_https_if_certificate_ready` for the HTTPS URL after cert-manager has
created the TLS certificate.

During bootstrap, the frontend starts with the HTTP fallback image so the app
can still serve traffic while cert-manager is issuing the TLS certificate. If
the `hospital-tls` certificate becomes ready, the script switches the frontend
deployment to the normal HTTPS image.

API routes are available through:

```text
/api
/Auth
/Users
/Department
/Appointments
/schedule
/Schedule
```

## SSH

Use the Terraform output:

```bash
terraform output ssh_command
```

Or connect manually:

```bash
ssh -i ec2-key.pem ec2-user@PUBLIC_IP
```

## Kubernetes Checks

After connecting to the instance:

```bash
sudo k3s kubectl get nodes
sudo k3s kubectl get pods
sudo k3s kubectl get ingress
```

View application resources:

```bash
sudo k3s kubectl get deployments,services,secrets
```

## Destroy

To remove the Terraform-managed AWS resources:

```bash
terraform destroy
```

## Security Notes

Keep these files local and out of Git:

```text
terraform.tfvars
*.pem
*.key
*.env
```

The repository `.gitignore` is configured to exclude local Terraform state, variable files, SSH keys, and generated secret files.

## License

MIT License
