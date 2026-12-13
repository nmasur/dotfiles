output "instance_id" {
  value = aws_instance.instance.id
}

output "ssm_command" {
  value = "aws ssm start-session --target ${aws_instance.instance.id}"
}
