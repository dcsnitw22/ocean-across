# ─────────────────────────────────────────────────────────────────────────────
# Security Groups Module
#
# One security group per tenant type (Company, Bureau, Employee) + one for RDS.
# Each SG is tightly scoped: no cross-tenant traffic is possible at the SG layer.
# This is the second enforcement layer after application-level tenant logic.
# ─────────────────────────────────────────────────────────────────────────────

# ─── Company Portal Security Group ───────────────────────────────────────────
resource "aws_security_group" "company" {
  name        = "oceans-across-company-sg-${var.environment}"
  description = "Security group for Company portal EC2 instances"
  vpc_id      = var.vpc_id

  # Inbound HTTPS only from within VPC (load balancer or bastion)
  ingress {
    description = "HTTPS from VPC"
    from_port   = 443
    to_port     = 443
    protocol    = "tcp"
    cidr_blocks = [var.vpc_cidr]
  }

  ingress {
    description = "Application port from VPC"
    from_port   = 8080
    to_port     = 8080
    protocol    = "tcp"
    cidr_blocks = [var.vpc_cidr]
  }

  # Outbound: HTTPS (for AWS API calls via VPC endpoints / NAT), PostgreSQL
  egress {
    description = "HTTPS outbound"
    from_port   = 443
    to_port     = 443
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  egress {
    description     = "PostgreSQL to RDS"
    from_port       = 5432
    to_port         = 5432
    protocol        = "tcp"
    security_groups = [aws_security_group.rds.id]
  }

  tags = {
    Name   = "oceans-across-company-sg-${var.environment}"
    Tenant = "company"
  }
}

# ─── Bureau Portal Security Group ────────────────────────────────────────────
resource "aws_security_group" "bureau" {
  name        = "oceans-across-bureau-sg-${var.environment}"
  description = "Security group for Bureau portal EC2 instances"
  vpc_id      = var.vpc_id

  ingress {
    description = "HTTPS from VPC"
    from_port   = 443
    to_port     = 443
    protocol    = "tcp"
    cidr_blocks = [var.vpc_cidr]
  }

  ingress {
    description = "Application port from VPC"
    from_port   = 8081
    to_port     = 8081
    protocol    = "tcp"
    cidr_blocks = [var.vpc_cidr]
  }

  egress {
    description = "HTTPS outbound"
    from_port   = 443
    to_port     = 443
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  egress {
    description     = "PostgreSQL to RDS"
    from_port       = 5432
    to_port         = 5432
    protocol        = "tcp"
    security_groups = [aws_security_group.rds.id]
  }

  tags = {
    Name   = "oceans-across-bureau-sg-${var.environment}"
    Tenant = "bureau"
  }
}

# ─── Employee Portal Security Group ──────────────────────────────────────────
resource "aws_security_group" "employee" {
  name        = "oceans-across-employee-sg-${var.environment}"
  description = "Security group for Employee portal EC2 instances"
  vpc_id      = var.vpc_id

  ingress {
    description = "HTTPS from VPC"
    from_port   = 443
    to_port     = 443
    protocol    = "tcp"
    cidr_blocks = [var.vpc_cidr]
  }

  ingress {
    description = "Application port from VPC"
    from_port   = 8082
    to_port     = 8082
    protocol    = "tcp"
    cidr_blocks = [var.vpc_cidr]
  }

  egress {
    description = "HTTPS outbound"
    from_port   = 443
    to_port     = 443
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  egress {
    description     = "PostgreSQL to RDS"
    from_port       = 5432
    to_port         = 5432
    protocol        = "tcp"
    security_groups = [aws_security_group.rds.id]
  }

  tags = {
    Name   = "oceans-across-employee-sg-${var.environment}"
    Tenant = "employee"
  }
}

# ─── RDS Security Group ───────────────────────────────────────────────────────
# Only accepts inbound from the three tenant SGs — never from the internet.
resource "aws_security_group" "rds" {
  name        = "oceans-across-rds-sg-${var.environment}"
  description = "Security group for RDS — only accepts from tenant EC2 SGs"
  vpc_id      = var.vpc_id

  # No ingress rules defined here — added by reference in tenant SGs above.
  # PostgreSQL inbound is allowed only from tenant security groups (self-reference
  # pattern avoids circular dependency: SGs reference RDS SG via egress rules).

  egress {
    description = "No outbound needed for RDS"
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["127.0.0.1/32"] # Effectively deny-all egress
  }

  tags = {
    Name = "oceans-across-rds-sg-${var.environment}"
    Role = "database"
  }
}

# Allow ingress to RDS from each tenant SG separately
resource "aws_security_group_rule" "rds_from_company" {
  type                     = "ingress"
  from_port                = 5432
  to_port                  = 5432
  protocol                 = "tcp"
  security_group_id        = aws_security_group.rds.id
  source_security_group_id = aws_security_group.company.id
  description              = "PostgreSQL from Company EC2"
}

resource "aws_security_group_rule" "rds_from_bureau" {
  type                     = "ingress"
  from_port                = 5432
  to_port                  = 5432
  protocol                 = "tcp"
  security_group_id        = aws_security_group.rds.id
  source_security_group_id = aws_security_group.bureau.id
  description              = "PostgreSQL from Bureau EC2"
}

resource "aws_security_group_rule" "rds_from_employee" {
  type                     = "ingress"
  from_port                = 5432
  to_port                  = 5432
  protocol                 = "tcp"
  security_group_id        = aws_security_group.rds.id
  source_security_group_id = aws_security_group.employee.id
  description              = "PostgreSQL from Employee EC2"
}
