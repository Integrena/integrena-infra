variable "utility_id" {
  description = "RFC-1123 single-tenant utility identifier (e.g., acme-power)."
  type        = string
  validation {
    condition     = can(regex("^[a-z0-9]([-a-z0-9]{0,40}[a-z0-9])?$", var.utility_id))
    error_message = "utility_id must be lowercase alphanumeric with hyphens (<= 42 chars)."
  }
}

variable "env" {
  description = "Deployment environment (dev, qa, uat, prod)."
  type        = string
  validation {
    condition     = contains(["dev", "qa", "uat", "prod"], var.env)
    error_message = "env must be one of dev, qa, uat, prod."
  }
}

variable "aws_region" {
  description = "Target AWS region inside the customer's AWS account."
  type        = string
}

variable "vpc_cidr" {
  description = "Private VPC CIDR block for the isolated Utility Cell."
  type        = string
  default     = "10.40.0.0/16"
}

variable "availability_zones" {
  description = "At least two Availability Zones for HA EKS, RDS Multi-AZ, and MSK."
  type        = list(string)
  validation {
    condition     = length(var.availability_zones) >= 2
    error_message = "At least two Availability Zones are required for High Availability."
  }
}

variable "kubernetes_version" {
  description = "Amazon EKS Kubernetes minor version."
  type        = string
  default     = "1.31"
}

variable "eks_node_instance_types" {
  description = "EC2 instance types for the private EKS managed node group."
  type        = list(string)
  default     = ["m7i.xlarge"]
}

variable "eks_node_desired_size" {
  description = "Initial desired worker node count in the private EKS node group."
  type        = number
  default     = 3
}

variable "eks_node_min_size" {
  description = "Minimum worker node count for HA scheduling."
  type        = number
  default     = 2
}

variable "eks_node_max_size" {
  description = "Maximum worker node count for storm surge autoscaling."
  type        = number
  default     = 10
}

variable "cell_namespace" {
  description = "Kubernetes namespace hosting the Integrena Utility Cell workloads (for IRSA trust)."
  type        = string
  default     = "integrena-cell"
}

variable "cell_release_name" {
  description = "Helm release name for the Integrena Utility Cell (for IRSA ServiceAccount binding)."
  type        = string
  default     = "integrena"
}

variable "postgres_instance_class" {
  description = "RDS PostgreSQL 16 Multi-AZ instance class."
  type        = string
  default     = "db.r6g.large"
}

variable "worm_retention_days" {
  description = "S3 Object Lock WORM retention period in days for Bronze/Audit compliance."
  type        = number
  default     = 2555 # 7 years regulatory retention
  validation {
    condition     = var.worm_retention_days >= 30
    error_message = "worm_retention_days must be at least 30 days."
  }
}

variable "argocd_chart_version" {
  description = "Pinned argo-cd Helm chart version for Per-Customer In-Cluster GitOps."
  type        = string
  default     = "7.7.16"
}

variable "bootstrap_argocd" {
  description = "Whether to bootstrap In-Cluster pull-only Argo CD after EKS creation."
  type        = bool
  default     = false
}

variable "tags" {
  description = "Additional customer-mandated resource tags."
  type        = map(string)
  default     = {}
}
