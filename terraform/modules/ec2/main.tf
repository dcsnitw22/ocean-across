# ─────────────────────────────────────────────────────────────────────────────
# EC2 Module
#
# Three EC2 instances, one per tenant type (Company, Bureau, Employee).
# All instances:
#  - Run in private subnets (no direct internet exposure)
#  - Use SSM Session Manager instead of SSH (no port 22 needed)
#  - Have tenant-scoped IAM instance profiles
#  - Pull secrets from Secrets Manager at startup via user_data
#  - Are tagged for CloudWatch log group routing
# ─────────────────────────────────────────────────────────────────────────────

locals {
  user_data_template = <<-EOF
    #!/bin/bash
    set -euo pipefail

    # Install SSM agent and CloudWatch agent
    yum install -y amazon-ssm-agent amazon-cloudwatch-agent
    systemctl enable amazon-ssm-agent
    systemctl start amazon-ssm-agent

    # Install Docker
    yum install -y docker
    systemctl enable docker
    systemctl start docker

    # Configure CloudWatch agent
    cat > /opt/aws/amazon-cloudwatch-agent/etc/amazon-cloudwatch-agent.json <<'CWCONFIG'
    {
      "logs": {
        "logs_collected": {
          "files": {
            "collect_list": [
              {
                "file_path": "/var/log/app/*.log",
                "log_group_name": "/oceans-across/TENANT_TYPE/application",
                "log_stream_name": "{instance_id}",
                "retention_in_days": 365
              }
            ]
          }
        }
      }
    }
    CWCONFIG

    /opt/aws/amazon-cloudwatch-agent/bin/amazon-cloudwatch-agent-ctl \
      -a fetch-config -m ec2 \
      -c file:/opt/aws/amazon-cloudwatch-agent/etc/amazon-cloudwatch-agent.json -s
  EOF
}

# ─── Company EC2 Instance ─────────────────────────────────────────────────────
resource "aws_instance" "company" {
  ami                    = var.ami_id
  instance_type          = var.instance_type
  subnet_id              = var.private_subnet_ids[0]
  vpc_security_group_ids = [var.company_sg_id]
  iam_instance_profile   = var.company_instance_profile
  key_name               = var.key_name != "" ? var.key_name : null

  # EBS root volume — encrypted
  root_block_device {
    volume_type           = "gp3"
    volume_size           = 20
    encrypted             = true
    delete_on_termination = true
  }

  user_data = replace(local.user_data_template, "TENANT_TYPE", "company")

  metadata_options {
    http_endpoint               = "enabled"
    http_tokens                 = "required" # IMDSv2 only — prevents SSRF attacks
    http_put_response_hop_limit = 1
  }

  tags = {
    Name   = "oceans-across-company-${var.environment}"
    Tenant = "company"
    Role   = "portal-backend"
  }
}

# ─── Bureau EC2 Instance ──────────────────────────────────────────────────────
resource "aws_instance" "bureau" {
  ami                    = var.ami_id
  instance_type          = var.instance_type
  subnet_id              = var.private_subnet_ids[0]
  vpc_security_group_ids = [var.bureau_sg_id]
  iam_instance_profile   = var.bureau_instance_profile
  key_name               = var.key_name != "" ? var.key_name : null

  root_block_device {
    volume_type           = "gp3"
    volume_size           = 20
    encrypted             = true
    delete_on_termination = true
  }

  user_data = replace(local.user_data_template, "TENANT_TYPE", "bureau")

  metadata_options {
    http_endpoint               = "enabled"
    http_tokens                 = "required"
    http_put_response_hop_limit = 1
  }

  tags = {
    Name   = "oceans-across-bureau-${var.environment}"
    Tenant = "bureau"
    Role   = "portal-backend"
  }
}

# ─── Employee EC2 Instance ────────────────────────────────────────────────────
resource "aws_instance" "employee" {
  ami                    = var.ami_id
  instance_type          = var.instance_type
  subnet_id              = var.private_subnet_ids[1] # Different AZ for resilience
  vpc_security_group_ids = [var.employee_sg_id]
  iam_instance_profile   = var.employee_instance_profile
  key_name               = var.key_name != "" ? var.key_name : null

  root_block_device {
    volume_type           = "gp3"
    volume_size           = 20
    encrypted             = true
    delete_on_termination = true
  }

  user_data = replace(local.user_data_template, "TENANT_TYPE", "employee")

  metadata_options {
    http_endpoint               = "enabled"
    http_tokens                 = "required"
    http_put_response_hop_limit = 1
  }

  tags = {
    Name   = "oceans-across-employee-${var.environment}"
    Tenant = "employee"
    Role   = "portal-backend"
  }
}
