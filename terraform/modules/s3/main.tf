# ─────────────────────────────────────────────────────────────────────────────
# S3 Module
#
# Single bucket with three tenant prefixes: company/, bureau/, employee/
# Bucket policy enforces prefix-level isolation independently of IAM roles.
# Even if an IAM role is misconfigured, the bucket policy acts as a hard stop.
#
# Features:
#  - Versioning enabled (required for payroll audit trail)
#  - AES-256 server-side encryption at rest (SSE-S3)
#  - Public access fully blocked
#  - Lifecycle rules to transition old versions to Glacier for cost control
#  - Access logging to a separate audit bucket
# ─────────────────────────────────────────────────────────────────────────────

resource "aws_s3_bucket" "payroll_docs" {
  bucket        = var.s3_bucket_name
  force_destroy = false # Prevent accidental deletion of payroll records

  tags = {
    Name        = var.s3_bucket_name
    DataClass   = "Sensitive-PII"
    Compliance  = "UK-GDPR"
  }
}

# ─── Block all public access ──────────────────────────────────────────────────
resource "aws_s3_bucket_public_access_block" "payroll_docs" {
  bucket = aws_s3_bucket.payroll_docs.id

  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

# ─── Versioning ───────────────────────────────────────────────────────────────
resource "aws_s3_bucket_versioning" "payroll_docs" {
  bucket = aws_s3_bucket.payroll_docs.id

  versioning_configuration {
    status = "Enabled"
  }
}

# ─── Server-Side Encryption at Rest ──────────────────────────────────────────
resource "aws_s3_bucket_server_side_encryption_configuration" "payroll_docs" {
  bucket = aws_s3_bucket.payroll_docs.id

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
    bucket_key_enabled = true
  }
}

# ─── Lifecycle Rules ──────────────────────────────────────────────────────────
resource "aws_s3_bucket_lifecycle_configuration" "payroll_docs" {
  bucket = aws_s3_bucket.payroll_docs.id

  # Current versions: keep in Standard for 90 days, then move to Glacier
  rule {
    id     = "transition-to-glacier"
    status = "Enabled"

    transition {
      days          = 90
      storage_class = "GLACIER"
    }

    # UK GDPR: retain payroll records for 6 years (72 months = ~2190 days)
    expiration {
      days = 2190
    }
  }

  # Non-current (old) versions: move to Glacier immediately, expire after 7 years
  rule {
    id     = "noncurrent-version-lifecycle"
    status = "Enabled"

    noncurrent_version_transition {
      noncurrent_days = 30
      storage_class   = "GLACIER"
    }

    noncurrent_version_expiration {
      noncurrent_days = 2555 # ~7 years
    }
  }
}

# ─── Access Logging Bucket ────────────────────────────────────────────────────
resource "aws_s3_bucket" "access_logs" {
  bucket        = "${var.s3_bucket_name}-access-logs"
  force_destroy = false

  tags = {
    Name      = "${var.s3_bucket_name}-access-logs"
    Purpose   = "S3AccessAuditLogs"
    Compliance = "UK-GDPR"
  }
}

resource "aws_s3_bucket_public_access_block" "access_logs" {
  bucket                  = aws_s3_bucket.access_logs.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_server_side_encryption_configuration" "access_logs" {
  bucket = aws_s3_bucket.access_logs.id
  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}

resource "aws_s3_bucket_logging" "payroll_docs" {
  bucket        = aws_s3_bucket.payroll_docs.id
  target_bucket = aws_s3_bucket.access_logs.id
  target_prefix = "payroll-docs-access-logs/"
}

# ─── Bucket Policy — prefix-level tenant isolation ────────────────────────────
# This policy is the infrastructure-layer enforcement. It is additive to IAM
# (both must allow for access to be granted) and acts as an independent guardrail.
resource "aws_s3_bucket_policy" "payroll_docs" {
  bucket = aws_s3_bucket.payroll_docs.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      # ── Deny access to anyone not matching a known tenant role ────────────
      {
        Sid    = "DenyNonTenantAccess"
        Effect = "Deny"
        Principal = "*"
        Action    = "s3:*"
        Resource  = [
          "arn:aws:s3:::${var.s3_bucket_name}",
          "arn:aws:s3:::${var.s3_bucket_name}/*"
        ]
        Condition = {
          StringNotLike = {
            "aws:PrincipalArn" = [
              var.company_role_arn,
              var.bureau_role_arn,
              var.employee_role_arn,
            ]
          }
        }
      },

      # ── Company role: only company/ prefix ───────────────────────────────
      {
        Sid    = "AllowCompanyPrefix"
        Effect = "Allow"
        Principal = { AWS = var.company_role_arn }
        Action = [
          "s3:GetObject",
          "s3:PutObject",
          "s3:DeleteObject",
          "s3:ListBucket"
        ]
        Resource = [
          "arn:aws:s3:::${var.s3_bucket_name}",
          "arn:aws:s3:::${var.s3_bucket_name}/company/*"
        ]
      },
      {
        Sid    = "DenyCompanyAccessToOtherPrefixes"
        Effect = "Deny"
        Principal = { AWS = var.company_role_arn }
        Action    = "s3:*"
        Resource  = [
          "arn:aws:s3:::${var.s3_bucket_name}/bureau/*",
          "arn:aws:s3:::${var.s3_bucket_name}/employee/*"
        ]
      },

      # ── Bureau role: only bureau/ prefix ─────────────────────────────────
      {
        Sid    = "AllowBureauPrefix"
        Effect = "Allow"
        Principal = { AWS = var.bureau_role_arn }
        Action = [
          "s3:GetObject",
          "s3:PutObject",
          "s3:DeleteObject",
          "s3:ListBucket"
        ]
        Resource = [
          "arn:aws:s3:::${var.s3_bucket_name}",
          "arn:aws:s3:::${var.s3_bucket_name}/bureau/*"
        ]
      },
      {
        Sid    = "DenyBureauAccessToOtherPrefixes"
        Effect = "Deny"
        Principal = { AWS = var.bureau_role_arn }
        Action    = "s3:*"
        Resource  = [
          "arn:aws:s3:::${var.s3_bucket_name}/company/*",
          "arn:aws:s3:::${var.s3_bucket_name}/employee/*"
        ]
      },

      # ── Employee role: read-only on employee/ prefix ──────────────────────
      {
        Sid    = "AllowEmployeePrefix"
        Effect = "Allow"
        Principal = { AWS = var.employee_role_arn }
        Action = [
          "s3:GetObject",
          "s3:ListBucket"
        ]
        Resource = [
          "arn:aws:s3:::${var.s3_bucket_name}",
          "arn:aws:s3:::${var.s3_bucket_name}/employee/*"
        ]
      },
      {
        Sid    = "DenyEmployeeAccessToOtherPrefixes"
        Effect = "Deny"
        Principal = { AWS = var.employee_role_arn }
        Action    = "s3:*"
        Resource  = [
          "arn:aws:s3:::${var.s3_bucket_name}/company/*",
          "arn:aws:s3:::${var.s3_bucket_name}/bureau/*"
        ]
      },

      # ── Enforce HTTPS only — deny any unencrypted transport ───────────────
      {
        Sid       = "DenyHTTP"
        Effect    = "Deny"
        Principal = "*"
        Action    = "s3:*"
        Resource  = [
          "arn:aws:s3:::${var.s3_bucket_name}",
          "arn:aws:s3:::${var.s3_bucket_name}/*"
        ]
        Condition = {
          Bool = { "aws:SecureTransport" = "false" }
        }
      }
    ]
  })

  depends_on = [aws_s3_bucket_public_access_block.payroll_docs]
}
