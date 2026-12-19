terraform {
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0" # ec2-instance module 5.x uses arguments removed in AWS provider 6.x
    }
  }
}

provider "aws" {
  region = "eu-west-3"
}
