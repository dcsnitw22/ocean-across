# ─────────────────────────────────────────────────────────────────────────────
# Monitoring — CloudWatch Alarms, Log Groups, SNS Topic
# Task 5: Observability for EC2 CPU, RDS connections, and critical failure alerts
# ─────────────────────────────────────────────────────────────────────────────

variable "environment"          { type = string }
variable "aws_region"           { type = string }
variable "aws_account_id"       { type = string }
variable "alert_email"          { type = string; default = "devops@oceansacross.com" }
variable "company_instance_id"  { type = string }
variable "bureau_instance_id"   { type = string }
variable "employee_instance_id" { type = string }
variable "rds_instance_id"      { type = string }

# ─── SNS Topic for Critical Alerts ───────────────────────────────────────────
resource "aws_sns_topic" "critical_alerts" {
  name              = "oceans-across-critical-alerts-${var.environment}"
  kms_master_key_id = "alias/aws/sns"

  tags = {
    Name = "oceans-across-critical-alerts"
  }
}

resource "aws_sns_topic_subscription" "email" {
  topic_arn = aws_sns_topic.critical_alerts.arn
  protocol  = "email"
  endpoint  = var.alert_email
}

# ─── CloudWatch Log Groups ────────────────────────────────────────────────────
# 365-day retention balances UK GDPR audit requirements with cost

resource "aws_cloudwatch_log_group" "company_app" {
  name              = "/oceans-across/company/application"
  retention_in_days = 365
  tags = { Tenant = "company" }
}

resource "aws_cloudwatch_log_group" "bureau_app" {
  name              = "/oceans-across/bureau/application"
  retention_in_days = 365
  tags = { Tenant = "bureau" }
}

resource "aws_cloudwatch_log_group" "employee_app" {
  name              = "/oceans-across/employee/application"
  retention_in_days = 365
  tags = { Tenant = "employee" }
}

resource "aws_cloudwatch_log_group" "infra" {
  name              = "/oceans-across/infrastructure"
  retention_in_days = 365
  tags = { Role = "infrastructure" }
}

resource "aws_cloudwatch_log_group" "rds_postgres" {
  name              = "/aws/rds/instance/oceans-across-postgres-${var.environment}/postgresql"
  retention_in_days = 365
  tags = { Role = "database" }
}

# ─── EC2 CPU Alarms — per tenant instance ────────────────────────────────────
locals {
  ec2_instances = {
    company  = var.company_instance_id
    bureau   = var.bureau_instance_id
    employee = var.employee_instance_id
  }
}

resource "aws_cloudwatch_metric_alarm" "ec2_cpu_high" {
  for_each = local.ec2_instances

  alarm_name          = "oceans-across-${each.key}-cpu-high-${var.environment}"
  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = 2
  metric_name         = "CPUUtilization"
  namespace           = "AWS/EC2"
  period              = 300 # 5 minutes
  statistic           = "Average"
  threshold           = 80
  alarm_description   = "CPU utilization > 80% for ${each.key} portal instance for 10 minutes"
  treat_missing_data  = "notBreaching"

  dimensions = {
    InstanceId = each.value
  }

  alarm_actions = [aws_sns_topic.critical_alerts.arn]
  ok_actions    = [aws_sns_topic.critical_alerts.arn]

  tags = {
    Tenant = each.key
  }
}

resource "aws_cloudwatch_metric_alarm" "ec2_status_check_failed" {
  for_each = local.ec2_instances

  alarm_name          = "oceans-across-${each.key}-status-check-failed-${var.environment}"
  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = 1
  metric_name         = "StatusCheckFailed"
  namespace           = "AWS/EC2"
  period              = 60
  statistic           = "Maximum"
  threshold           = 0
  alarm_description   = "EC2 status check failed for ${each.key} portal — instance may be unreachable"
  treat_missing_data  = "breaching"

  dimensions = {
    InstanceId = each.value
  }

  alarm_actions = [aws_sns_topic.critical_alerts.arn]

  tags = {
    Tenant = each.key
  }
}

# ─── RDS Connection Count Alarm ───────────────────────────────────────────────
resource "aws_cloudwatch_metric_alarm" "rds_connections_high" {
  alarm_name          = "oceans-across-rds-connections-high-${var.environment}"
  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = 2
  metric_name         = "DatabaseConnections"
  namespace           = "AWS/RDS"
  period              = 300
  statistic           = "Average"
  threshold           = 80 # db.t3.micro max_connections ~ 100
  alarm_description   = "RDS connection count > 80 — approaching max_connections limit"
  treat_missing_data  = "notBreaching"

  dimensions = {
    DBInstanceIdentifier = var.rds_instance_id
  }

  alarm_actions = [aws_sns_topic.critical_alerts.arn]
  ok_actions    = [aws_sns_topic.critical_alerts.arn]
}

# ─── RDS Publicly Accessible Detection (Task 5 Runbook trigger) ───────────────
# AWS Config rule is the proper mechanism; this CW alarm catches RDS restart events
resource "aws_cloudwatch_metric_alarm" "rds_free_storage_low" {
  alarm_name          = "oceans-across-rds-storage-low-${var.environment}"
  comparison_operator = "LessThanThreshold"
  evaluation_periods  = 1
  metric_name         = "FreeStorageSpace"
  namespace           = "AWS/RDS"
  period              = 300
  statistic           = "Average"
  threshold           = 5368709120 # 5 GB in bytes
  alarm_description   = "RDS free storage < 5 GB — disk space critical"
  treat_missing_data  = "breaching"

  dimensions = {
    DBInstanceIdentifier = var.rds_instance_id
  }

  alarm_actions = [aws_sns_topic.critical_alerts.arn]
}

# ─── AWS Config Rule — RDS must not be publicly accessible ───────────────────
resource "aws_config_config_rule" "rds_not_public" {
  name = "oceans-across-rds-not-publicly-accessible"

  source {
    owner             = "AWS"
    source_identifier = "RDS_INSTANCE_PUBLIC_ACCESS_CHECK"
  }

  tags = {
    Compliance = "UK-GDPR"
  }
}

# EventBridge rule: trigger SNS if Config detects RDS is public
resource "aws_cloudwatch_event_rule" "rds_public_access_detected" {
  name        = "oceans-across-rds-public-access-detected"
  description = "Fires if AWS Config flags RDS instance as publicly accessible"

  event_pattern = jsonencode({
    source      = ["aws.config"]
    detail-type = ["Config Rules Compliance Change"]
    detail = {
      configRuleName = ["oceans-across-rds-not-publicly-accessible"]
      newEvaluationResult = {
        complianceType = ["NON_COMPLIANT"]
      }
    }
  })
}

resource "aws_cloudwatch_event_target" "rds_public_alert" {
  rule      = aws_cloudwatch_event_rule.rds_public_access_detected.name
  target_id = "SendToSNS"
  arn       = aws_sns_topic.critical_alerts.arn
}

output "sns_topic_arn" { value = aws_sns_topic.critical_alerts.arn }
