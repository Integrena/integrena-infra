variable "utility_id" {
  description = "RFC-1123 single-tenant utility identifier (e.g., acme-power)."
  type        = string
  validation {
    condition     = can(regex("^[a-z0-9]([-a-z0-9]{0,24}[a-z0-9])?$", var.utility_id))
    error_message = "utility_id must be lowercase alphanumeric with hyphens (<= 26 chars)."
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

variable "location" {
  description = "Target Azure region inside the customer's subscription."
  type        = string
}

variable "vnet_cidr" {
  description = "Private VNet address space for the isolated Utility Cell."
  type        = string
  default     = "10.50.0.0/16"
}

variable "kubernetes_version" {
  description = "Azure AKS Kubernetes version."
  type        = string
  default     = "1.31"
}

variable "postgres_sku_name" {
  description = "Azure Database for PostgreSQL Flexible Server 16 SKU."
  type        = string
  default     = "GP_Standard_D4ds_v5"
}

variable "postgres_admin_password" {
  description = "Initial PostgreSQL administrator password (supplied via ephemeral CI secret or Key Vault)."
  type        = string
  sensitive   = true
}

variable "worm_retention_days" {
  description = "Immutable blob WORM retention period in days."
  type        = number
  default     = 2555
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
  description = "Whether to bootstrap In-Cluster pull-only Argo CD after AKS creation."
  type        = bool
  default     = false
}

variable "tags" {
  description = "Additional customer-mandated Azure tags."
  type        = map(string)
  default     = {}
}
