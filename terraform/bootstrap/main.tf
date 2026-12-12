terraform {
  required_version = ">= 1.6.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
    random = {
      source  = "hashicorp/random"
      version = "~> 3.6"
    }
  }
}

variable "aws_region" {
  description = "AWS region for Terraform remote state S3 bucket"
  type        = string
  default     = "ap-southeast-2"
}

variable "force_destroy" {
  description = "Allow destroying the state bucket even if state versions exist (keep false in production)"
  type        = bool
  default     = false
}

provider "aws" {
  region = var.aws_region
}

data "aws_caller_identity" "current" {}

resource "random_id" "suffix" {
  byte_length = 4
}

resource "aws_s3_bucket" "tfstate" {
  bucket        = "novacloud-bg-tfstate-${data.aws_caller_identity.current.account_id}-${random_id.suffix.hex}"
  force_destroy = var.force_destroy

  tags = {
    Name      = "novacloud-bg-tfstate"
    Project   = "novacloud-bg"
    ManagedBy = "Terraform-Bootstrap"
  }
}

resource "aws_s3_bucket_versioning" "tfstate" {
  bucket = aws_s3_bucket.tfstate.id
  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_s3_bucket_server_side_encryption_configuration" "tfstate" {
  bucket = aws_s3_bucket.tfstate.id
  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}

resource "aws_s3_bucket_public_access_block" "tfstate" {
  bucket                  = aws_s3_bucket.tfstate.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

output "tfstate_bucket_name" {
  description = "Created S3 bucket name for Terraform remote state"
  value       = aws_s3_bucket.tfstate.id
}
