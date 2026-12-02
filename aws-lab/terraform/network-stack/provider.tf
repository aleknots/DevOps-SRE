terraform {
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "= 4.67.0"
    }
  }
  backend "s3" {
    bucket         = "sre-devops"
    key            = "network-stack/terraform.tfstate"
    region         = "us-east-1"
    encrypt        = true
    dynamodb_table = "devops-aws-remote-backend-locks"
  }
}

provider "aws" {
  region = "us-east-1" # Ou a região de sua preferência
}
