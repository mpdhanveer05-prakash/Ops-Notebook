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

variable "region" {
  type        = string
  description = "AWS region for the lab."
  default     = "eu-west-1"
}

variable "owner" {
  type        = string
  description = "Your name or handle, used in the owner tag."
}

variable "alert_email" {
  type        = string
  description = "Address that receives the budget alerts."
}

variable "monthly_limit_usd" {
  type        = string
  description = "Budget limit in USD (a string, as the provider expects)."
  default     = "5"
}

resource "aws_budgets_budget" "lab" {
  name         = "c13-lab11-monthly"
  budget_type  = "COST"
  limit_amount = var.monthly_limit_usd
  limit_unit   = "USD"
  time_unit    = "MONTHLY"

  notification {
    comparison_operator        = "GREATER_THAN"
    threshold                  = 50
    threshold_type             = "PERCENTAGE"
    notification_type          = "ACTUAL"
    subscriber_email_addresses = [var.alert_email]
  }

  notification {
    comparison_operator        = "GREATER_THAN"
    threshold                  = 100
    threshold_type             = "PERCENTAGE"
    notification_type          = "FORECASTED"
    subscriber_email_addresses = [var.alert_email]
  }
}
