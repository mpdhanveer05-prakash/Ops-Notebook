terraform {
  required_version = ">= 1.9.0"
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
  }
}

# Credentials come from the environment (AWS_PROFILE after `aws sso login`): never from this file.
provider "aws" {
  region = var.region

  default_tags {
    tags = {
      project = "c13-lab11"
      owner   = var.owner
      purpose = "learning"
    }
  }
}
