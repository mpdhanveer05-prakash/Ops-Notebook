variable "region" {
  type        = string
  description = "AWS region for the lab."
  default     = "eu-west-1"
}

variable "owner" {
  type        = string
  description = "Your name or handle, used in the owner tag."
}

variable "allowed_cidr" {
  type        = string
  description = "CIDR allowed to reach the web page, for example 203.0.113.7/32. Never 0.0.0.0/0 in this lab."

  validation {
    condition     = can(cidrhost(var.allowed_cidr, 0)) && var.allowed_cidr != "0.0.0.0/0"
    error_message = "allowed_cidr must be a valid CIDR and must not be 0.0.0.0/0."
  }
}

variable "instance_type" {
  type        = string
  description = "Instance type. t3.micro is Free-plan eligible for accounts created on or after 15 July 2025; older accounts: t2.micro or t3.micro."
  default     = "t3.micro"
}

variable "vpc_cidr" {
  type    = string
  default = "10.42.0.0/16"
}
