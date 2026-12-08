output "cell_endpoints" {
  description = "Standardized cloud-agnostic endpoint contract consumed by charts/integrena-cell."
  value = {
    cluster_name            = google_container_cluster.cell.name
    postgres_host           = google_sql_database_instance.postgres.private_ip_address
    postgres_port           = 5432
    kafka_bootstrap_servers = var.kafka_bootstrap_servers
    object_store_scheme     = "gcs"
    object_store_endpoint   = "https://storage.googleapis.com"
    object_store_bucket     = google_storage_bucket.data.name
    object_store_allow_http = false
  }
}

output "secret_store_config" {
  description = "External Secrets Operator (ESO) backend metadata for GCP Secret Manager."
  value = {
    provider         = "gcp"
    project_id       = var.project_id
    kms_key_id       = google_kms_crypto_key.cell.id
    eso_sa_email     = google_service_account.eso.email
    secret_store_ref = "utility-secret-store"
  }
}

output "workload_identity_service_accounts" {
  description = "Least-privilege GCP Workload Identity Service Accounts mapped to Kubernetes ServiceAccounts."
  value = {
    eso          = google_service_account.eso.email
    ami_bulk     = google_service_account.ami_bulk.email
    api_readonly = google_service_account.api_readonly.email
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
