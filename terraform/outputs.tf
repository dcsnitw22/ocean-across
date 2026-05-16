output "vpc_id" {
  description = "ID of the main VPC"
  value       = module.vpc.vpc_id
}

output "private_subnet_ids" {
  description = "IDs of private subnets"
  value       = module.vpc.private_subnet_ids
}

output "public_subnet_ids" {
  description = "IDs of public subnets"
  value       = module.vpc.public_subnet_ids
}

output "company_instance_id" {
  description = "EC2 instance ID for the Company portal service"
  value       = module.ec2.company_instance_id
}

output "bureau_instance_id" {
  description = "EC2 instance ID for the Bureau portal service"
  value       = module.ec2.bureau_instance_id
}

output "employee_instance_id" {
  description = "EC2 instance ID for the Employee portal service"
  value       = module.ec2.employee_instance_id
}

output "rds_endpoint" {
  description = "RDS PostgreSQL endpoint — private subnet only, not publicly accessible"
  value       = module.rds.rds_endpoint
  sensitive   = true
}

output "s3_bucket_arn" {
  description = "ARN of the payroll documents S3 bucket"
  value       = module.s3.bucket_arn
}

output "company_role_arn" {
  description = "IAM role ARN for Company portal EC2 instances"
  value       = module.iam.company_role_arn
}

output "bureau_role_arn" {
  description = "IAM role ARN for Bureau portal EC2 instances"
  value       = module.iam.bureau_role_arn
}

output "employee_role_arn" {
  description = "IAM role ARN for Employee portal EC2 instances"
  value       = module.iam.employee_role_arn
}
