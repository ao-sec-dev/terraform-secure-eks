variable "name" {
  description = "Cluster name. Also used as a prefix for the IAM roles, KMS alias and log group."
  type        = string

  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{1,38}$", var.name))
    error_message = "name must be 2 to 39 characters: lower-case letters, digits and hyphens, starting with a letter."
  }
}

variable "kubernetes_version" {
  description = "EKS Kubernetes version."
  type        = string
  default     = "1.37"
}

variable "vpc_id" {
  description = "VPC that holds the cluster."
  type        = string
}

variable "private_subnet_ids" {
  description = "Private subnets for the control plane network interfaces and the nodes. At least two, in different availability zones."
  type        = list(string)

  validation {
    condition     = length(var.private_subnet_ids) >= 2
    error_message = "private_subnet_ids needs at least two subnets in different availability zones."
  }
}

variable "endpoint_public_access" {
  description = "Expose the Kubernetes API on a public endpoint. Off by default: the API is reachable only from inside the VPC."
  type        = bool
  default     = false
}

variable "public_access_cidrs" {
  description = "CIDRs allowed to reach the public endpoint, when it is enabled. Never 0.0.0.0/0."
  type        = list(string)
  default     = []

  validation {
    condition     = !contains(var.public_access_cidrs, "0.0.0.0/0")
    error_message = "public_access_cidrs must not contain 0.0.0.0/0."
  }
}

variable "cluster_admin_role_arns" {
  description = "IAM role ARNs that get cluster-admin through EKS access entries. The identity running Terraform gets no implicit admin access."
  type        = list(string)
  default     = []
}

variable "create_autoscaling_service_linked_role" {
  description = "Create the AWSServiceRoleForAutoScaling service-linked role. The KMS key policy names it, and KMS rejects the policy if the role does not exist. Set to true only in an account where the role does not exist yet; creating it twice fails."
  type        = bool
  default     = false
}

variable "log_retention_days" {
  description = "Retention of the control plane logs in CloudWatch."
  type        = number
  default     = 365
}

variable "node_instance_types" {
  description = "Instance types for the managed node group."
  type        = list(string)
  default     = ["m7g.large"]
}

variable "node_ami_type" {
  description = "AMI type for the managed node group. Must match the instance architecture."
  type        = string
  default     = "BOTTLEROCKET_ARM_64"
}

variable "node_desired_size" {
  type    = number
  default = 2
}

variable "node_min_size" {
  type    = number
  default = 2
}

variable "node_max_size" {
  type    = number
  default = 4
}

variable "node_disk_size_gb" {
  type    = number
  default = 50
}

variable "tags" {
  description = "Tags added to every resource."
  type        = map(string)
  default     = {}
}
