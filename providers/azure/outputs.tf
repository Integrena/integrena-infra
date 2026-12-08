output "cell_endpoints" {
  description = "Standardized cloud-agnostic endpoint contract consumed by charts/integrena-cell."
  value = {
    cluster_name            = azurerm_kubernetes_cluster.cell.name
    postgres_host           = azurerm_postgresql_flexible_server.postgres.fqdn
    postgres_port           = 5432
    kafka_bootstrap_servers = "${azurerm_eventhub_namespace.storm_bus.name}.servicebus.windows.net:9093"
    object_store_scheme     = "azblob"
    object_store_endpoint   = azurerm_storage_account.data.primary_blob_endpoint
    object_store_bucket     = azurerm_storage_container.medallion.name
    object_store_allow_http = false
  }
}

output "secret_store_config" {
  description = "External Secrets Operator (ESO) backend metadata for Azure Key Vault."
  value = {
    provider         = "azure"
    vault_uri        = azurerm_key_vault.cell.vault_uri
    tenant_id        = data.azurerm_client_config.current.tenant_id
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
