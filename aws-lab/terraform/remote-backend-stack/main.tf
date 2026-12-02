terraform {
  required_version = ">= 1.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "= 4.67.0"
    }
    random = {
      source  = "hashicorp/random"
      version = ">= 3.5.0"
    }
  }
}

provider "aws" {
  region = "us-east-1"
}

variable "authentication" {
  type = object({
    assume_role_arn = string
    region          = string
  })

  default = {
    assume_role_arn = "arn:aws:iam::123456789012:role/CursoDevOpsAWSRole" # troque pela role da sua conta (-var ou tfvars)
    region          = "us-east-1"
  }
}

variable "bucket_name" {
  description = "The name of the S3 bucket for the Terraform state."
  type        = string
  default     = "sre-devops-tf"
}

resource "random_id" "suffix" {
  byte_length = 4
}

locals {
  resolved_bucket_name = var.bucket_name
}

variable "dynamodb_table_name" {
  description = "The name of the DynamoDB table for the Terraform state lock."
  type        = string
  default     = "devops-aws-remote-backend-locks"
}

# S3 bucket for remote state
resource "aws_s3_bucket" "this" {
  bucket        = local.resolved_bucket_name
  force_destroy = true
}

resource "aws_s3_bucket_versioning" "this" {
  bucket = aws_s3_bucket.this.id

  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_s3_bucket_server_side_encryption_configuration" "this" {
  bucket = aws_s3_bucket.this.id

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "aws:kms"
    }
  }
}

resource "aws_s3_bucket_public_access_block" "this" {
  bucket = aws_s3_bucket.this.id

  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

# DynamoDB lock table
resource "aws_dynamodb_table" "this" {
  name         = var.dynamodb_table_name
  billing_mode = "PAY_PER_REQUEST"
  hash_key     = "LockID"

  attribute {
    name = "LockID"
    type = "S"
  }

  point_in_time_recovery { enabled = true }

  tags = {
    Name        = var.dynamodb_table_name
    Description = "Terraform State Lock Table"
    Purpose     = "State Locking"
  }
}

output "dynamodb_table_name" { value = aws_dynamodb_table.this.name }
output "s3_bucket_name" { value = aws_s3_bucket.this.id }
