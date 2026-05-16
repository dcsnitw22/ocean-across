terraform {
  required_version = ">= 1.5.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }

  # Remote state — uncomment and configure for live deployments
  # backend "s3" {
  #   bucket         = "oceans-across-tfstate"
  #   key            = "payroll-platform/terraform.tfstate"
  #   region         = "eu-west-2"
  #   encrypt        = true
  #   dynamodb_table = "terraform-state-lock"
  # }
}

provider "aws" {
  region = var.aws_region

  default_tags {
    tags = {
      Project     = "OceansAcrossPayroll"
      Environment = var.environment
      ManagedBy   = "Terraform"
      Compliance  = "UK-GDPR"
    }
  }
}

# ─────────────────────────────────────────────
# VPC Module
# ─────────────────────────────────────────────
module "vpc" {
  source = "./modules/vpc"

  environment         = var.environment
  vpc_cidr            = var.vpc_cidr
  availability_zones  = var.availability_zones
  public_subnet_cidrs = var.public_subnet_cidrs
  private_subnet_cidrs = var.private_subnet_cidrs
}

# ─────────────────────────────────────────────
# Security Groups Module
# ─────────────────────────────────────────────
module "security_groups" {
  source = "./modules/security-groups"

  environment = var.environment
  vpc_id      = module.vpc.vpc_id
  vpc_cidr    = var.vpc_cidr
}

# ─────────────────────────────────────────────
# IAM Module
# ─────────────────────────────────────────────
module "iam" {
  source = "./modules/iam"

  environment     = var.environment
  s3_bucket_name  = var.s3_bucket_name
  aws_region      = var.aws_region
  aws_account_id  = var.aws_account_id
}

# ─────────────────────────────────────────────
# S3 Module
# ─────────────────────────────────────────────
module "s3" {
  source = "./modules/s3"

  environment        = var.environment
  s3_bucket_name     = var.s3_bucket_name
  company_role_arn   = module.iam.company_role_arn
  bureau_role_arn    = module.iam.bureau_role_arn
  employee_role_arn  = module.iam.employee_role_arn
}

# ─────────────────────────────────────────────
# RDS Module
# ─────────────────────────────────────────────
module "rds" {
  source = "./modules/rds"

  environment             = var.environment
  private_subnet_ids      = module.vpc.private_subnet_ids
  rds_security_group_id   = module.security_groups.rds_sg_id
  db_password_secret_arn  = var.db_password_secret_arn
}

# ─────────────────────────────────────────────
# EC2 Module — one instance per tenant type
# ─────────────────────────────────────────────
module "ec2" {
  source = "./modules/ec2"

  environment              = var.environment
  ami_id                   = var.ami_id
  instance_type            = "t3.micro"
  private_subnet_ids       = module.vpc.private_subnet_ids
  public_subnet_ids        = module.vpc.public_subnet_ids
  company_sg_id            = module.security_groups.company_sg_id
  bureau_sg_id             = module.security_groups.bureau_sg_id
  employee_sg_id           = module.security_groups.employee_sg_id
  company_instance_profile = module.iam.company_instance_profile
  bureau_instance_profile  = module.iam.bureau_instance_profile
  employee_instance_profile = module.iam.employee_instance_profile
  key_name                 = var.key_name
}
