# ─────────────────────────────────────────────────────────────────────────────
# RDS Module
#
# PostgreSQL 15 in a private subnet. Key properties:
#  - publicly_accessible = false (cannot be reached from internet)
#  - storage_encrypted = true with AES-256
#  - Automated backups with 7-day retention (GDPR audit requirement)
#  - Deletion protection enabled in production
#  - Password retrieved from Secrets Manager at apply time — never hardcoded
# ─────────────────────────────────────────────────────────────────────────────

# Retrieve DB password from Secrets Manager — no hardcoded credential
data "aws_secretsmanager_secret_version" "db_password" {
  secret_id = var.db_password_secret_arn
}

resource "aws_db_subnet_group" "main" {
  name       = "oceans-across-db-subnet-group-${var.environment}"
  subnet_ids = var.private_subnet_ids

  tags = {
    Name = "oceans-across-db-subnet-group-${var.environment}"
  }
}

resource "aws_db_instance" "postgres" {
  identifier = "oceans-across-postgres-${var.environment}"

  engine         = "postgres"
  engine_version = "15.4"
  instance_class = "db.t3.micro"

  # Storage
  allocated_storage     = 20
  max_allocated_storage = 100 # Allow autoscaling up to 100 GB
  storage_type          = "gp2"
  storage_encrypted     = true # AES-256 encryption at rest

  # Credentials — sourced from Secrets Manager, never hardcoded
  db_name  = "payrolldb"
  username = "payroll_admin"
  password = jsondecode(data.aws_secretsmanager_secret_version.db_password.secret_string)["password"]

  # Network — private only, never public
  db_subnet_group_name   = aws_db_subnet_group.main.name
  vpc_security_group_ids = [var.rds_security_group_id]
  publicly_accessible    = false
  multi_az               = var.environment == "prod" ? true : false

  # Backups
  backup_retention_period   = 7     # 7 days of automated backups
  backup_window             = "03:00-04:00" # UTC off-peak
  maintenance_window        = "Mon:04:00-Mon:05:00"
  delete_automated_backups  = false

  # Protection
  deletion_protection       = var.environment == "prod" ? true : false
  skip_final_snapshot       = var.environment == "prod" ? false : true
  final_snapshot_identifier = var.environment == "prod" ? "oceans-across-final-snapshot" : null

  # Monitoring
  monitoring_interval          = 60
  monitoring_role_arn          = aws_iam_role.rds_enhanced_monitoring.arn
  performance_insights_enabled = true
  enabled_cloudwatch_logs_exports = ["postgresql", "upgrade"]

  # SSL enforcement via parameter group
  parameter_group_name = aws_db_parameter_group.postgres.name

  tags = {
    Name       = "oceans-across-postgres-${var.environment}"
    DataClass  = "Sensitive-PII"
    Compliance = "UK-GDPR"
  }
}

# ─── Parameter Group — enforce SSL ───────────────────────────────────────────
resource "aws_db_parameter_group" "postgres" {
  name   = "oceans-across-pg15-${var.environment}"
  family = "postgres15"

  # Require SSL for all connections — rds.force_ssl = 1
  parameter {
    name  = "rds.force_ssl"
    value = "1"
  }

  # Log all connections for audit trail
  parameter {
    name  = "log_connections"
    value = "1"
  }

  parameter {
    name  = "log_disconnections"
    value = "1"
  }

  # Log slow queries (anything > 1 second)
  parameter {
    name  = "log_min_duration_statement"
    value = "1000"
  }

  tags = {
    Name = "oceans-across-pg15-params-${var.environment}"
  }
}

# ─── IAM Role for Enhanced Monitoring ────────────────────────────────────────
resource "aws_iam_role" "rds_enhanced_monitoring" {
  name = "oceans-across-rds-monitoring-${var.environment}"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Action    = "sts:AssumeRole"
      Effect    = "Allow"
      Principal = { Service = "monitoring.rds.amazonaws.com" }
    }]
  })
}

resource "aws_iam_role_policy_attachment" "rds_enhanced_monitoring" {
  role       = aws_iam_role.rds_enhanced_monitoring.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AmazonRDSEnhancedMonitoringRole"
}
