output "rds_endpoint"      { value = aws_db_instance.postgres.endpoint }
output "rds_instance_id"   { value = aws_db_instance.postgres.id }
output "rds_db_name"       { value = aws_db_instance.postgres.db_name }
