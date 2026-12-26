variable "region" {
  type    = string
  default = "us-east-1"
}

variable "name" {
  type    = string
  default = "secure-eks-demo"
}

variable "availability_zones" {
  description = "Two zones in the region."
  type        = list(string)
  default     = ["us-east-1a", "us-east-1b"]

  validation {
    condition     = length(var.availability_zones) == 2
    error_message = "availability_zones must list exactly two zones."
  }
}

variable "vpc_cidr" {
  type    = string
  default = "10.0.0.0/16"
}

variable "cluster_admin_role_arns" {
  description = "IAM roles that get cluster-admin. Example: arn:aws:iam::123456789012:role/platform-admin"
  type        = list(string)
  default     = []
}
