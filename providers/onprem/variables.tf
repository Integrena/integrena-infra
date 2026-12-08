variable "utility_id" {
  description = "RFC-1123 single-tenant utility identifier."
  type        = string
  validation {
    condition     = can(regex("^[a-z0-9]([-a-z0-9]{0,40}[a-z0-9])?$", var.utility_id))
    error_message = "utility_id must be lowercase alphanumeric with hyphens."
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

variable "cluster_name" {
  description = "Customer private-cloud / bare-metal Kubernetes cluster identifier."
  type        = string
  default     = "utility-onprem-k8s"
}

variable "platform_namespace" {
  description = "Dedicated namespace for self-hosted stateful operators (CloudNativePG, Strimzi, MinIO, OpenBao)."
  type        = string
  default     = "integrena-platform"
}

variable "helm_registry_mirror" {
  description = "Optional air-gapped private OCI Helm registry prefix (e.g., oci://harbor.utility.local/charts)."
  type        = string
  default     = ""
}

variable "cnpg_chart_version" {
  description = "Pinned CloudNativePG Operator Helm chart version."
  type        = string
  default     = "0.22.1"
}

variable "strimzi_chart_version" {
  description = "Pinned Strimzi Kafka Operator Helm chart version."
  type        = string
  default     = "0.44.0"
}

variable "minio_operator_chart_version" {
  description = "Pinned MinIO Operator Helm chart version (S3-compatible WORM Object Lock)."
  type        = string
  default     = "6.0.4"
}

variable "openbao_chart_version" {
  description = "Pinned OpenBao (OSS Vault) Helm chart version."
  type        = string
  default     = "0.10.2"
}

variable "eso_chart_version" {
  description = "Pinned External Secrets Operator Helm chart version."
  type        = string
  default     = "0.10.7"
}

variable "argocd_chart_version" {
  description = "Pinned argo-cd Helm chart version for Per-Customer In-Cluster GitOps."
  type        = string
  default     = "7.7.16"
}

variable "bootstrap_argocd" {
  description = "Whether to bootstrap In-Cluster pull-only Argo CD."
  type        = bool
  default     = true
}
