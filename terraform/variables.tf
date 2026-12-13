variable "project_name" {
  description = "Project prefix used across all AWS resource names and tags"
  type        = string
  default     = "novacloud-bg"
}

variable "environment" {
  description = "Deployment environment name (e.g., dev, prod)"
  type        = string
  default     = "prod"
}

variable "owner" {
  description = "Student/Owner identifier for cost attribution tags"
  type        = string
  default     = "btech-devops-student"
}

variable "aws_region" {
  description = "AWS region to deploy infrastructure into"
  type        = string
  default     = "ap-southeast-2"
}

variable "vpc_cidr" {
  description = "CIDR block for the project VPC"
  type        = string
  default     = "10.0.0.0/16"
}

variable "public_subnet_cidrs" {
  description = "CIDR blocks for the two public subnets across two AZs"
  type        = list(string)
  default     = ["10.0.1.0/24", "10.0.2.0/24"]

  validation {
    condition     = length(var.public_subnet_cidrs) == 2
    error_message = "Exactly 2 public subnet CIDRs are required for Multi-AZ ALB."
  }
}

variable "private_subnet_cidrs" {
  description = "CIDR blocks for the two private subnets across two AZs"
  type        = list(string)
  default     = ["10.0.11.0/24", "10.0.12.0/24"]

  validation {
    condition     = length(var.private_subnet_cidrs) == 2
    error_message = "Exactly 2 private subnet CIDRs are required for Multi-AZ high availability."
  }
}

variable "nat_mode" {
  description = "Outbound internet mechanism for private subnets: 'instance' (Free Tier t3.micro) or 'gateway' (Managed NAT Gateway)"
  type        = string
  default     = "instance"

  validation {
    condition     = contains(["instance", "gateway"], var.nat_mode)
    error_message = "nat_mode must be either 'instance' or 'gateway'."
  }
}

variable "app_port" {
  description = "TCP port on which the Flask/Gunicorn application listens"
  type        = number
  default     = 5000
}

variable "instance_type" {
  description = "EC2 instance type for application and NAT instances (t3.micro is Free Tier eligible)"
  type        = string
  default     = "t3.micro"
}

variable "asg_min_size" {
  description = "Minimum number of instances in the Blue/Green Auto Scaling Group"
  type        = number
  default     = 1
}

variable "asg_max_size" {
  description = "Maximum number of instances in the Blue/Green Auto Scaling Group"
  type        = number
  default     = 3
}

variable "asg_desired_capacity" {
  description = "Desired number of instances in the initial Blue Auto Scaling Group"
  type        = number
  default     = 1
}

variable "github_repo" {
  description = "GitHub repository in owner/repo format"
  type        = string
  default     = "akg-tech/blue-green-cicd"
}

variable "github_branch" {
  description = "GitHub branch that triggers the production CI/CD pipeline"
  type        = string
  default     = "main"
}

variable "alert_email" {
  description = "Email address for SNS manual approval and CloudWatch alarm notifications"
  type        = string
  default     = "alerts@example.com"
}

variable "termination_wait_minutes" {
  description = "Minutes to keep old Blue instances alive after Green cutover before terminating"
  type        = number
  default     = 5
}

variable "enable_codebuild" {
  description = "Include CodeBuild stage inside CodePipeline (set false while account CodeBuild quota L-9D07B6EF is 0)"
  type        = bool
  default     = true
}
