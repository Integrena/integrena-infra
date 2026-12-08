output "cell_endpoints" {
  description = "Standardized cloud-agnostic endpoint contract consumed by charts/integrena-cell."
  value = {
    cluster_name            = var.cluster_name
    postgres_host           = "integrena-pg-rw.${var.platform_namespace}.svc.cluster.local"
    postgres_port           = 5432
    kafka_bootstrap_servers = "integrena-kafka-kafka-bootstrap.${var.platform_namespace}.svc.cluster.local:9093"
    object_store_scheme     = "s3"
    object_store_endpoint   = "https://minio.${var.platform_namespace}.svc.cluster.local:9000"
    object_store_bucket     = "integrena-worm-data"
    object_store_allow_http = false
  }
}

output "secret_store_config" {
  description = "External Secrets Operator (ESO) backend metadata for OpenBao / Vault."
  value = {
    provider         = "openbao"
    server_url       = "https://openbao.${var.platform_namespace}.svc.cluster.local:8200"
    secret_store_ref = "utility-secret-store"
  }
}

output "argocd_bootstrap_info" {
  description = "Per-Customer In-Cluster Argo CD deployment status."
  value = {
    bootstrapped  = var.bootstrap_argocd
    namespace     = "argocd"
    chart_version = var.argocd_chart_version
  }
}
