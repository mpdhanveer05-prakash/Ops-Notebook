terraform {
  required_version = ">= 1.9.0"
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
  }
}

# Offline provider settings so that `plan` works without an AWS account (lab only).
provider "aws" {
  region                      = "eu-west-1"
  access_key                  = "lab-not-a-real-key"
  secret_key                  = "lab-not-a-real-key"
  skip_credentials_validation = true
  skip_requesting_account_id  = true
  skip_metadata_api_check     = true
  skip_region_validation      = true
}

# Brewbase menu images, served to customers.
resource "aws_s3_bucket" "menu_images" {
  bucket = "brewbase-menu-images-example"

  tags = {
    app         = "brewbase"
    cost-centre = "cc-1042"
  }
}

# Customer managed key for the bucket (rotation on).
resource "aws_kms_key" "menu_images" {
  description         = "Brewbase menu images"
  enable_key_rotation = true

  tags = {
    app         = "brewbase"
    cost-centre = "cc-1042"
  }
}

resource "aws_s3_bucket_server_side_encryption_configuration" "menu_images" {
  bucket = aws_s3_bucket.menu_images.id

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm     = "aws:kms"
      kms_master_key_id = aws_kms_key.menu_images.arn
    }
  }
}

resource "aws_s3_bucket_public_access_block" "menu_images" {
  bucket                  = aws_s3_bucket.menu_images.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

# Web tier firewall.
resource "aws_security_group" "web" {
  name        = "brewbase-web"
  description = "Brewbase web tier"
  vpc_id      = "vpc-00000000000000000"

  # Public HTTPS is the product: customers reach the web tier from anywhere.
  # trivy:ignore:AVD-AWS-0107
  ingress {
    description = "HTTPS from anywhere"
    from_port   = 443
    to_port     = 443
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = {
    app         = "brewbase"
    cost-centre = "cc-1042"
  }
}

# Data volume for the orders database host.
resource "aws_ebs_volume" "orders_data" {
  availability_zone = "eu-west-1a"
  size              = 20
  type              = "gp3"
  encrypted         = true

  tags = {
    app         = "brewbase"
    cost-centre = "cc-1042"
  }
}
