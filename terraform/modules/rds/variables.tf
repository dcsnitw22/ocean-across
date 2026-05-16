variable "environment"            { type = string }
variable "private_subnet_ids"     { type = list(string) }
variable "rds_security_group_id"  { type = string }
variable "db_password_secret_arn" { type = string }
