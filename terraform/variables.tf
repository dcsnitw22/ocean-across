variable "aws_region" {
  description = "AWS region — must be UK/EU for GDPR data residency compliance"
  type        = string
  default     = "eu-west-2" # London — primary UK region

  validation {
    condition     = contains(["eu-west-2", "eu-west-1", "eu-central-1"], var.aws_region)
    error_message = "Region must be within EU/UK for UK GDPR compliance."
  }
}

variable "environment" {
  description = "Deployment environment"
  type        = string
  default     = "dev"

  validation {
    condition     = contains(["dev", "staging", "prod"], var.environment)
    error_message = "Environment must be dev, staging, or prod."
  }
}

variable "aws_account_id" {
  description = "AWS Account ID — used to scope IAM policies"
  type        = string
  sensitive   = true
}

variable "vpc_cidr" {
  description = "CIDR block for the main VPC"
  type        = string
  default     = "10.0.0.0/16"
}

variable "availability_zones" {
  description = "List of availability zones to use (minimum two for HA)"
  type        = list(string)
  default     = ["eu-west-2a", "eu-west-2b"]
}

variable "public_subnet_cidrs" {
  description = "CIDR blocks for public subnets (one per AZ) — hosts load balancers / NAT gateways only"
  type        = list(string)
  default     = ["10.0.1.0/24", "10.0.2.0/24"]
}

variable "private_subnet_cidrs" {
  description = "CIDR blocks for private subnets (one per AZ) — hosts EC2 instances and RDS"
  type        = list(string)
  default     = ["10.0.10.0/24", "10.0.11.0/24"]
}

variable "s3_bucket_name" {
  description = "Name for the S3 documents / payroll reports bucket"
  type        = string
  default     = "oceans-across-payroll-docs"
}

variable "ami_id" {
  description = "AMI ID for EC2 instances — use latest Amazon Linux 2023 in eu-west-2"
  type        = string
  default     = "ami-0eb260c4d5475b901" # Amazon Linux 2023 eu-west-2 (update before deploying)
}

variable "key_name" {
  description = "EC2 key pair name for SSH access (used in dev only; use SSM in prod)"
  type        = string
  default     = ""
}

variable "db_password_secret_arn" {
  description = "ARN of the Secrets Manager secret holding the RDS master password"
  type        = string
  sensitive   = true
  default     = "" # Populated by bootstrap script or CI/CD
}
