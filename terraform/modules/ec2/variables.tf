variable "environment"               { type = string }
variable "ami_id"                     { type = string }
variable "instance_type"              { type = string }
variable "private_subnet_ids"         { type = list(string) }
variable "public_subnet_ids"          { type = list(string) }
variable "company_sg_id"              { type = string }
variable "bureau_sg_id"               { type = string }
variable "employee_sg_id"             { type = string }
variable "company_instance_profile"   { type = string }
variable "bureau_instance_profile"    { type = string }
variable "employee_instance_profile"  { type = string }
variable "key_name"                   { type = string; default = "" }
