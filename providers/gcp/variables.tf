variable "project_id" {
  description = "Customer GCP Project ID hosting the isolated Utility Cell."
  type        = string
}

variable "utility_id" {
  description = "RFC-1123 single-tenant utility identifier."
  type        = string
  validation {
    condition     = can(regex("^[a-z0-9]([-a-z0-9]{0,30}[a-z0-9])?$", var.utility_id))
    error_message = "utility_id must be lowercase alphanumeric with hyphens (<= 32 chars)."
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

variable "region" {
  description = "Target GCP region inside the customer's project."
  type        = string
}

variable "subnet_cidr" {
  description = "Private GKE subnet CIDR block."
  type        = string
  default     = "10.60.0.0/20"
}

variable "master_ipv4_cidr_block" {
  description = "Private /28 CIDR for the GKE control plane."
  type        = string
  default     = "172.16.0.0/28"
}

variable "gke_node_machine_type" {
  description = "GCE machine type for the private GKE Shielded workload node pool."
  type        = string
  default     = "e2-standard-4"
}

variable "cell_namespace" {
  description = "Kubernetes namespace hosting the Integrena Utility Cell workloads (for Workload Identity)."
  type        = string
  default     = "integrena-cell"
}

variable "cell_release_name" {
  description = "Helm release name for the Integrena Utility Cell (for Workload Identity SA binding)."
  type        = string
  default     = "integrena"
}

variable "worm_retention_seconds" {
  description = "GCS Bucket Lock retention duration in seconds (default 7 years)."
  type        = number
  default     = 220752000
  validation {
    condition     = var.worm_retention_seconds >= 2592000
    error_message = "worm_retention_seconds must be at least 30 days (2592000s)."
  }
}

variable "kafka_bootstrap_servers" {
  description = "Customer-managed GCP Managed Service for Apache Kafka or Confluent private bootstrap endpoint."
  type        = string
  default     = "kafka.integrena-cell.svc.cluster.local:9093"
}

variable "argocd_chart_version" {
  description = "Pinned argo-cd Helm chart version for Per-Customer In-Cluster GitOps."
  type        = string
  default     = "7.7.16"
}

variable "bootstrap_argocd" {
  description = "Whether to bootstrap In-Cluster pull-only Argo CD after GKE creation."
  type        = bool
  default     = false
}

variable "labels" {
  description = "Additional customer-mandated GCP labels."
  type        = map(string)
  default     = {}
}
