output "aws_account_id" {
  description = "Active AWS Account ID"
  value       = data.aws_caller_identity.current.account_id
}

output "aws_region" {
  description = "Active AWS Region"
  value       = var.aws_region
}

output "vpc_id" {
  description = "VPC ID"
  value       = aws_vpc.main.id
}

output "public_subnet_ids" {
  description = "List of Public Subnet IDs across 2 AZs"
  value       = aws_subnet.public[*].id
}

output "private_subnet_ids" {
  description = "List of Private Subnet IDs across 2 AZs"
  value       = aws_subnet.private[*].id
}

output "alb_security_group_id" {
  description = "Security Group ID for Application Load Balancer"
  value       = aws_security_group.alb.id
}

output "app_ec2_security_group_id" {
  description = "Security Group ID for Private Application EC2 Instances"
  value       = aws_security_group.app_ec2.id
}

output "s3_vpc_endpoint_id" {
  description = "Gateway VPC Endpoint ID for S3"
  value       = aws_vpc_endpoint.s3.id
}

output "nat_mode" {
  description = "Active private subnet outbound NAT mode"
  value       = var.nat_mode
}

output "alb_dns_name" {
  description = "Public DNS endpoint of the Application Load Balancer"
  value       = aws_lb.main.dns_name
}

output "alb_url" {
  description = "Public HTTP URL of the deployed web application"
  value       = "http://${aws_lb.main.dns_name}"
}

output "alb_target_group_arn" {
  description = "ARN of the ALB target group"
  value       = aws_lb_target_group.app.arn
}

output "blue_asg_name" {
  description = "Initial Blue Auto Scaling Group name"
  value       = aws_autoscaling_group.blue.name
}
