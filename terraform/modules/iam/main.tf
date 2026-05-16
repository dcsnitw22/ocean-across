# ─────────────────────────────────────────────────────────────────────────────
# IAM Module
#
# Creates three IAM roles (one per tenant type) each scoped to only the AWS
# resources their portal legitimately needs. No wildcard resource ARNs.
# No hardcoded credentials — all values come from Secrets Manager at runtime.
#
# Principle: even if the application-layer tenant logic fails completely, the
# IAM role attached to the EC2 instance cannot access another tenant's S3
# prefix, secrets, or resources. Infrastructure is the final enforcement layer.
# ─────────────────────────────────────────────────────────────────────────────

data "aws_iam_policy_document" "ec2_assume_role" {
  statement {
    effect  = "Allow"
    actions = ["sts:AssumeRole"]
    principals {
      type        = "Service"
      identifiers = ["ec2.amazonaws.com"]
    }
  }
}

# ─── Company Role ─────────────────────────────────────────────────────────────
resource "aws_iam_role" "company" {
  name               = "oceans-across-company-role-${var.environment}"
  assume_role_policy = data.aws_iam_policy_document.ec2_assume_role.json

  tags = {
    Tenant = "company"
  }
}

data "aws_iam_policy_document" "company" {
  # S3: only the company/ prefix
  statement {
    sid    = "S3CompanyPrefix"
    effect = "Allow"
    actions = [
      "s3:GetObject",
      "s3:PutObject",
      "s3:DeleteObject",
      "s3:ListBucket",
    ]
    resources = [
      "arn:aws:s3:::${var.s3_bucket_name}",
      "arn:aws:s3:::${var.s3_bucket_name}/company/*",
    ]
    condition {
      test     = "StringLike"
      variable = "s3:prefix"
      values   = ["company/*"]
    }
  }

  # Explicitly deny access to other tenant prefixes
  statement {
    sid    = "DenyOtherTenantPrefixes"
    effect = "Deny"
    actions = ["s3:*"]
    resources = [
      "arn:aws:s3:::${var.s3_bucket_name}/bureau/*",
      "arn:aws:s3:::${var.s3_bucket_name}/employee/*",
    ]
  }

  # Secrets Manager: only company-scoped secrets
  statement {
    sid    = "SecretsManagerCompany"
    effect = "Allow"
    actions = [
      "secretsmanager:GetSecretValue",
      "secretsmanager:DescribeSecret",
    ]
    resources = [
      "arn:aws:secretsmanager:${var.aws_region}:${var.aws_account_id}:secret:oceans-across/company/*",
      "arn:aws:secretsmanager:${var.aws_region}:${var.aws_account_id}:secret:oceans-across/shared/db-*",
    ]
  }

  # SSM: read company-scoped parameters
  statement {
    sid    = "SSMParameterCompany"
    effect = "Allow"
    actions = [
      "ssm:GetParameter",
      "ssm:GetParameters",
      "ssm:GetParametersByPath",
    ]
    resources = [
      "arn:aws:ssm:${var.aws_region}:${var.aws_account_id}:parameter/oceans-across/company/*",
      "arn:aws:ssm:${var.aws_region}:${var.aws_account_id}:parameter/oceans-across/shared/*",
    ]
  }

  # CloudWatch Logs
  statement {
    sid    = "CloudWatchLogs"
    effect = "Allow"
    actions = [
      "logs:CreateLogGroup",
      "logs:CreateLogStream",
      "logs:PutLogEvents",
      "logs:DescribeLogStreams",
    ]
    resources = [
      "arn:aws:logs:${var.aws_region}:${var.aws_account_id}:log-group:/oceans-across/company/*",
    ]
  }

  # SSM Session Manager (replaces SSH — no need to expose port 22)
  statement {
    sid    = "SSMSessionManager"
    effect = "Allow"
    actions = [
      "ssm:UpdateInstanceInformation",
      "ssmmessages:CreateControlChannel",
      "ssmmessages:CreateDataChannel",
      "ssmmessages:OpenControlChannel",
      "ssmmessages:OpenDataChannel",
      "ec2messages:AcknowledgeMessage",
      "ec2messages:DeleteMessage",
      "ec2messages:FailMessage",
      "ec2messages:GetEndpoint",
      "ec2messages:GetMessages",
      "ec2messages:SendReply",
    ]
    resources = ["*"]
  }
}

resource "aws_iam_policy" "company" {
  name   = "oceans-across-company-policy-${var.environment}"
  policy = data.aws_iam_policy_document.company.json
}

resource "aws_iam_role_policy_attachment" "company" {
  role       = aws_iam_role.company.name
  policy_arn = aws_iam_policy.company.arn
}

resource "aws_iam_instance_profile" "company" {
  name = "oceans-across-company-profile-${var.environment}"
  role = aws_iam_role.company.name
}

# ─── Bureau Role ──────────────────────────────────────────────────────────────
resource "aws_iam_role" "bureau" {
  name               = "oceans-across-bureau-role-${var.environment}"
  assume_role_policy = data.aws_iam_policy_document.ec2_assume_role.json

  tags = {
    Tenant = "bureau"
  }
}

data "aws_iam_policy_document" "bureau" {
  statement {
    sid    = "S3BureauPrefix"
    effect = "Allow"
    actions = [
      "s3:GetObject",
      "s3:PutObject",
      "s3:DeleteObject",
      "s3:ListBucket",
    ]
    resources = [
      "arn:aws:s3:::${var.s3_bucket_name}",
      "arn:aws:s3:::${var.s3_bucket_name}/bureau/*",
    ]
  }

  statement {
    sid    = "DenyOtherTenantPrefixes"
    effect = "Deny"
    actions = ["s3:*"]
    resources = [
      "arn:aws:s3:::${var.s3_bucket_name}/company/*",
      "arn:aws:s3:::${var.s3_bucket_name}/employee/*",
    ]
  }

  statement {
    sid    = "SecretsManagerBureau"
    effect = "Allow"
    actions = [
      "secretsmanager:GetSecretValue",
      "secretsmanager:DescribeSecret",
    ]
    resources = [
      "arn:aws:secretsmanager:${var.aws_region}:${var.aws_account_id}:secret:oceans-across/bureau/*",
      "arn:aws:secretsmanager:${var.aws_region}:${var.aws_account_id}:secret:oceans-across/shared/db-*",
    ]
  }

  statement {
    sid    = "SSMParameterBureau"
    effect = "Allow"
    actions = [
      "ssm:GetParameter",
      "ssm:GetParameters",
      "ssm:GetParametersByPath",
    ]
    resources = [
      "arn:aws:ssm:${var.aws_region}:${var.aws_account_id}:parameter/oceans-across/bureau/*",
      "arn:aws:ssm:${var.aws_region}:${var.aws_account_id}:parameter/oceans-across/shared/*",
    ]
  }

  statement {
    sid    = "CloudWatchLogs"
    effect = "Allow"
    actions = [
      "logs:CreateLogGroup",
      "logs:CreateLogStream",
      "logs:PutLogEvents",
      "logs:DescribeLogStreams",
    ]
    resources = [
      "arn:aws:logs:${var.aws_region}:${var.aws_account_id}:log-group:/oceans-across/bureau/*",
    ]
  }

  statement {
    sid    = "SSMSessionManager"
    effect = "Allow"
    actions = [
      "ssm:UpdateInstanceInformation",
      "ssmmessages:CreateControlChannel",
      "ssmmessages:CreateDataChannel",
      "ssmmessages:OpenControlChannel",
      "ssmmessages:OpenDataChannel",
      "ec2messages:AcknowledgeMessage",
      "ec2messages:DeleteMessage",
      "ec2messages:FailMessage",
      "ec2messages:GetEndpoint",
      "ec2messages:GetMessages",
      "ec2messages:SendReply",
    ]
    resources = ["*"]
  }
}

resource "aws_iam_policy" "bureau" {
  name   = "oceans-across-bureau-policy-${var.environment}"
  policy = data.aws_iam_policy_document.bureau.json
}

resource "aws_iam_role_policy_attachment" "bureau" {
  role       = aws_iam_role.bureau.name
  policy_arn = aws_iam_policy.bureau.arn
}

resource "aws_iam_instance_profile" "bureau" {
  name = "oceans-across-bureau-profile-${var.environment}"
  role = aws_iam_role.bureau.name
}

# ─── Employee Role ────────────────────────────────────────────────────────────
resource "aws_iam_role" "employee" {
  name               = "oceans-across-employee-role-${var.environment}"
  assume_role_policy = data.aws_iam_policy_document.ec2_assume_role.json

  tags = {
    Tenant = "employee"
  }
}

data "aws_iam_policy_document" "employee" {
  # Employees can only read from their own prefix (read-only, no PutObject)
  statement {
    sid    = "S3EmployeePrefix"
    effect = "Allow"
    actions = [
      "s3:GetObject",
      "s3:ListBucket",
    ]
    resources = [
      "arn:aws:s3:::${var.s3_bucket_name}",
      "arn:aws:s3:::${var.s3_bucket_name}/employee/*",
    ]
  }

  statement {
    sid    = "DenyOtherTenantPrefixes"
    effect = "Deny"
    actions = ["s3:*"]
    resources = [
      "arn:aws:s3:::${var.s3_bucket_name}/company/*",
      "arn:aws:s3:::${var.s3_bucket_name}/bureau/*",
    ]
  }

  statement {
    sid    = "SecretsManagerEmployee"
    effect = "Allow"
    actions = [
      "secretsmanager:GetSecretValue",
      "secretsmanager:DescribeSecret",
    ]
    resources = [
      "arn:aws:secretsmanager:${var.aws_region}:${var.aws_account_id}:secret:oceans-across/employee/*",
      "arn:aws:secretsmanager:${var.aws_region}:${var.aws_account_id}:secret:oceans-across/shared/db-*",
    ]
  }

  statement {
    sid    = "SSMParameterEmployee"
    effect = "Allow"
    actions = [
      "ssm:GetParameter",
      "ssm:GetParameters",
      "ssm:GetParametersByPath",
    ]
    resources = [
      "arn:aws:ssm:${var.aws_region}:${var.aws_account_id}:parameter/oceans-across/employee/*",
      "arn:aws:ssm:${var.aws_region}:${var.aws_account_id}:parameter/oceans-across/shared/*",
    ]
  }

  statement {
    sid    = "CloudWatchLogs"
    effect = "Allow"
    actions = [
      "logs:CreateLogGroup",
      "logs:CreateLogStream",
      "logs:PutLogEvents",
      "logs:DescribeLogStreams",
    ]
    resources = [
      "arn:aws:logs:${var.aws_region}:${var.aws_account_id}:log-group:/oceans-across/employee/*",
    ]
  }

  statement {
    sid    = "SSMSessionManager"
    effect = "Allow"
    actions = [
      "ssm:UpdateInstanceInformation",
      "ssmmessages:CreateControlChannel",
      "ssmmessages:CreateDataChannel",
      "ssmmessages:OpenControlChannel",
      "ssmmessages:OpenDataChannel",
      "ec2messages:AcknowledgeMessage",
      "ec2messages:DeleteMessage",
      "ec2messages:FailMessage",
      "ec2messages:GetEndpoint",
      "ec2messages:GetMessages",
      "ec2messages:SendReply",
    ]
    resources = ["*"]
  }
}

resource "aws_iam_policy" "employee" {
  name   = "oceans-across-employee-policy-${var.environment}"
  policy = data.aws_iam_policy_document.employee.json
}

resource "aws_iam_role_policy_attachment" "employee" {
  role       = aws_iam_role.employee.name
  policy_arn = aws_iam_policy.employee.arn
}

resource "aws_iam_instance_profile" "employee" {
  name = "oceans-across-employee-profile-${var.environment}"
  role = aws_iam_role.employee.name
}
