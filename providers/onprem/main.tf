locals {
  use_mirror = length(trimspace(var.helm_registry_mirror)) > 0
  ns_labels = {
    "integrena.io/utility-id"            = var.utility_id
    "integrena.io/env"                   = var.env
    "integrena.io/managed-by"            = "opentofu"
    "pod-security.kubernetes.io/enforce" = "restricted"
    "pod-security.kubernetes.io/audit"   = "restricted"
    "pod-security.kubernetes.io/warn"    = "restricted"
  }
}

resource "kubernetes_namespace_v1" "platform" {
  metadata {
    name   = var.platform_namespace
    labels = local.ns_labels
  }
}

# 1. CloudNativePG Operator (HA PostgreSQL 16 + WAL PITR on Kubernetes)
resource "helm_release" "cnpg" {
  name       = "cnpg"
  repository = local.use_mirror ? var.helm_registry_mirror : "https://cloudnative-pg.github.io/charts"
  chart      = "cloudnative-pg"
  version    = var.cnpg_chart_version
  namespace  = kubernetes_namespace_v1.platform.metadata[0].name
  atomic     = true
  wait       = true
}

# 2. Strimzi Kafka Operator (TLS-encrypted Storm Outage Event Bus on Kubernetes)
resource "helm_release" "strimzi" {
  name       = "strimzi-kafka-operator"
  repository = local.use_mirror ? var.helm_registry_mirror : "oci://quay.io/strimzi-helm"
  chart      = "strimzi-kafka-operator"
  version    = var.strimzi_chart_version
  namespace  = kubernetes_namespace_v1.platform.metadata[0].name
  atomic     = true
  wait       = true
}

# 3. MinIO Operator (S3-Compatible Object Storage with Native WORM Object Lock)
resource "helm_release" "minio_operator" {
  name       = "minio-operator"
  repository = local.use_mirror ? var.helm_registry_mirror : "https://operator.min.io"
  chart      = "operator"
  version    = var.minio_operator_chart_version
  namespace  = kubernetes_namespace_v1.platform.metadata[0].name
  atomic     = true
  wait       = true
}

# 4. OpenBao (OSS Vault-compatible KMS & Secrets Engine)
resource "helm_release" "openbao" {
  name       = "openbao"
  repository = local.use_mirror ? var.helm_registry_mirror : "https://openbao.github.io/openbao-helm"
  chart      = "openbao"
  version    = var.openbao_chart_version
  namespace  = kubernetes_namespace_v1.platform.metadata[0].name
  atomic     = true
  wait       = true

  set {
    name  = "server.ha.enabled"
    value = "true"
  }

  set {
    name  = "server.ha.raft.enabled"
    value = "true"
  }
}

# 5. External Secrets Operator (syncs OpenBao secrets into isolated cell namespaces)
resource "helm_release" "external_secrets" {
  name       = "external-secrets"
  repository = local.use_mirror ? var.helm_registry_mirror : "https://charts.external-secrets.io"
  chart      = "external-secrets"
  version    = var.eso_chart_version
  namespace  = kubernetes_namespace_v1.platform.metadata[0].name
  atomic     = true
  wait       = true

  set {
    name  = "installCRDs"
    value = "true"
  }
}

# 6. Per-Customer In-Cluster Argo CD (Pull-Only GitOps Agent)
resource "helm_release" "argocd" {
  count            = var.bootstrap_argocd ? 1 : 0
  name             = "argocd"
  repository       = local.use_mirror ? var.helm_registry_mirror : "https://argoproj.github.io/argo-helm"
  chart            = "argo-cd"
  version          = var.argocd_chart_version
  namespace        = "argocd"
  create_namespace = true
  atomic           = true
  wait             = true
  values           = [file("${path.module}/../../gitops/argocd/argocd-values.yaml")]
}
