output "company_role_arn"          { value = aws_iam_role.company.arn }
output "bureau_role_arn"           { value = aws_iam_role.bureau.arn }
output "employee_role_arn"         { value = aws_iam_role.employee.arn }
output "company_instance_profile"  { value = aws_iam_instance_profile.company.name }
output "bureau_instance_profile"   { value = aws_iam_instance_profile.bureau.name }
output "employee_instance_profile" { value = aws_iam_instance_profile.employee.name }
