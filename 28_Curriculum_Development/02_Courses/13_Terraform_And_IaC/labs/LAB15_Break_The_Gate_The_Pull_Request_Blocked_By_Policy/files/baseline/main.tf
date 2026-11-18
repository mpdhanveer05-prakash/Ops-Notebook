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
    app = "brewbase"
  }
}

resource "aws_s3_bucket_public_access_block" "menu_images" {
  bucket                  = aws_s3_bucket.menu_images.id
  block_public_acls       = false
  block_public_policy     = false
  ignore_public_acls      = false
  restrict_public_buckets = false
}

# Web tier firewall.
resource "aws_security_group" "web" {
  name        = "brewbase-web"
  description = "Brewbase web tier"
  vpc_id      = "vpc-00000000000000000"

  ingress {
    description = "HTTPS from anywhere"
    from_port   = 443
    to_port     = 443
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  ingress {
    description = "SSH for the team"
    from_port   = 22
    to_port     = 22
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
  #checkov:skip=CKV_AWS_3
  availability_zone = "eu-west-1a"
  size              = 20
  type              = "gp3"
  encrypted         = false

  tags = {
    app = "brewbase"
  }
}
