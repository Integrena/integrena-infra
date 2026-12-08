locals {
  name_prefix  = "integrena-${var.utility_id}-${var.env}"
  storage_name = substr(replace("ig${var.utility_id}${var.env}data", "-", ""), 0, 24)
  kv_name      = substr(replace("kv-${var.utility_id}-${var.env}", "_", "-"), 0, 24)
  common_tags = merge(
    {
      "integrena_utility_id" = var.utility_id
      "integrena_env"        = var.env
      "managed_by"           = "opentofu"
    },
    var.tags
  )
}

data "azurerm_client_config" "current" {}

resource "azurerm_resource_group" "cell" {
  name     = "rg-${local.name_prefix}"
  location = var.location
  tags     = local.common_tags
}

# -----------------------------------------------------------------------------
# 1. Private Virtual Network & Delegated Subnets
# -----------------------------------------------------------------------------
resource "azurerm_virtual_network" "cell" {
  name                = "vnet-${local.name_prefix}"
  address_space       = [var.vnet_cidr]
  location            = azurerm_resource_group.cell.location
  resource_group_name = azurerm_resource_group.cell.name
  tags                = local.common_tags
}

resource "azurerm_subnet" "aks" {
  name                 = "snet-aks"
  resource_group_name  = azurerm_resource_group.cell.name
  virtual_network_name = azurerm_virtual_network.cell.name
  address_prefixes     = [cidrsubnet(var.vnet_cidr, 4, 0)]
}

resource "azurerm_subnet" "private_endpoints" {
  name                 = "snet-private-endpoints"
  resource_group_name  = azurerm_resource_group.cell.name
  virtual_network_name = azurerm_virtual_network.cell.name
  address_prefixes     = [cidrsubnet(var.vnet_cidr, 4, 4)]
}

resource "azurerm_subnet" "postgres" {
  name                 = "snet-postgres"
  resource_group_name  = azurerm_resource_group.cell.name
  virtual_network_name = azurerm_virtual_network.cell.name
  address_prefixes     = [cidrsubnet(var.vnet_cidr, 4, 8)]

  delegation {
    name = "postgres-flexible-delegation"
    service_delegation {
      name = "Microsoft.DBforPostgreSQL/flexibleServers"
      actions = [
        "Microsoft.Network/virtualNetworks/subnets/join/action",
      ]
    }
  }
}

# -----------------------------------------------------------------------------
# 2. Azure Key Vault (Private Endpoint, RBAC, Purge Protection, 90d Soft Delete)
# -----------------------------------------------------------------------------
resource "azurerm_key_vault" "cell" {
  name                          = local.kv_name
  location                      = azurerm_resource_group.cell.location
  resource_group_name           = azurerm_resource_group.cell.name
  tenant_id                     = data.azurerm_client_config.current.tenant_id
  sku_name                      = "standard"
  enable_rbac_authorization     = true
  purge_protection_enabled      = true
  soft_delete_retention_days    = 90
  public_network_access_enabled = false

  network_acls {
    default_action = "Deny"
    bypass         = "AzureServices"
  }

  tags = local.common_tags
}

resource "azurerm_private_dns_zone" "key_vault" {
  name                = "privatelink.vaultcore.azure.net"
  resource_group_name = azurerm_resource_group.cell.name
  tags                = local.common_tags
}

resource "azurerm_private_dns_zone_virtual_network_link" "key_vault" {
  name                  = "link-kv-${local.name_prefix}"
  private_dns_zone_name = azurerm_private_dns_zone.key_vault.name
  resource_group_name   = azurerm_resource_group.cell.name
  virtual_network_id    = azurerm_virtual_network.cell.id
}

resource "azurerm_private_endpoint" "key_vault" {
  name                = "pe-kv-${local.name_prefix}"
  location            = azurerm_resource_group.cell.location
  resource_group_name = azurerm_resource_group.cell.name
  subnet_id           = azurerm_subnet.private_endpoints.id

  private_service_connection {
    name                           = "psc-kv-${local.name_prefix}"
    private_connection_resource_id = azurerm_key_vault.cell.id
    subresource_names              = ["vault"]
    is_manual_connection           = false
  }

  private_dns_zone_group {
    name                 = "kv-dns-zone-group"
    private_dns_zone_ids = [azurerm_private_dns_zone.key_vault.id]
  }

  tags = local.common_tags
}

# -----------------------------------------------------------------------------
# 3. ADLS Gen2 Storage Account (Private Endpoint, TLS 1.2+, Double Encryption, WORM)
# -----------------------------------------------------------------------------
resource "azurerm_storage_account" "data" {
  name                              = local.storage_name
  resource_group_name               = azurerm_resource_group.cell.name
  location                          = azurerm_resource_group.cell.location
  account_tier                      = "Standard"
  account_replication_type          = "ZRS"
  min_tls_version                   = "TLS1_2"
  https_traffic_only_enabled        = true
  infrastructure_encryption_enabled = true
  allow_nested_items_to_be_public   = false
  public_network_access_enabled     = false
  shared_access_key_enabled         = false

  network_rules {
    default_action = "Deny"
    bypass         = ["AzureServices"]
  }

  blob_properties {
    versioning_enabled = true
    delete_retention_policy {
      days = 30
    }
  }

  immutability_policy {
    allow_protected_append_writes = true
    state                         = "Unlocked"
    period_since_creation_in_days = var.worm_retention_days
  }

  tags = local.common_tags
}

resource "azurerm_storage_container" "medallion" {
  name                  = "integrena-data"
  storage_account_id    = azurerm_storage_account.data.id
  container_access_type = "private"
}

resource "azurerm_private_dns_zone" "storage_blob" {
  name                = "privatelink.blob.core.windows.net"
  resource_group_name = azurerm_resource_group.cell.name
  tags                = local.common_tags
}

resource "azurerm_private_dns_zone_virtual_network_link" "storage_blob" {
  name                  = "link-blob-${local.name_prefix}"
  private_dns_zone_name = azurerm_private_dns_zone.storage_blob.name
  resource_group_name   = azurerm_resource_group.cell.name
  virtual_network_id    = azurerm_virtual_network.cell.id
}

resource "azurerm_private_endpoint" "storage_blob" {
  name                = "pe-blob-${local.name_prefix}"
  location            = azurerm_resource_group.cell.location
  resource_group_name = azurerm_resource_group.cell.name
  subnet_id           = azurerm_subnet.private_endpoints.id

  private_service_connection {
    name                           = "psc-blob-${local.name_prefix}"
    private_connection_resource_id = azurerm_storage_account.data.id
    subresource_names              = ["blob"]
    is_manual_connection           = false
  }

  private_dns_zone_group {
    name                 = "blob-dns-zone-group"
    private_dns_zone_ids = [azurerm_private_dns_zone.storage_blob.id]
  }

  tags = local.common_tags
}

# -----------------------------------------------------------------------------
# 4. Private AKS Cluster + Dedicated User Workload Node Pool
# -----------------------------------------------------------------------------
resource "azurerm_kubernetes_cluster" "cell" {
  name                              = "aks-${local.name_prefix}"
  location                          = azurerm_resource_group.cell.location
  resource_group_name               = azurerm_resource_group.cell.name
  dns_prefix                        = local.name_prefix
  kubernetes_version                = var.kubernetes_version
  private_cluster_enabled           = true
  oidc_issuer_enabled               = true
  workload_identity_enabled         = true
  role_based_access_control_enabled = true
  local_account_disabled            = true
  azure_policy_enabled              = true

  default_node_pool {
    name                         = "system"
    node_count                   = 2
    vm_size                      = "Standard_D4s_v5"
    vnet_subnet_id               = azurerm_subnet.aks.id
    temporary_name_for_rotation  = "systemrot"
    only_critical_addons_enabled = true
  }

  identity {
    type = "SystemAssigned"
  }

  network_profile {
    network_plugin = "azure"
    network_policy = "azure"
  }

  tags = local.common_tags
}

resource "azurerm_kubernetes_cluster_node_pool" "workloads" {
  name                  = "workloads"
  kubernetes_cluster_id = azurerm_kubernetes_cluster.cell.id
  mode                  = "User"
  vm_size               = "Standard_D4s_v5"
  auto_scaling_enabled  = true
  min_count             = 2
  max_count             = 10
  vnet_subnet_id        = azurerm_subnet.aks.id
  zones                 = ["1", "2", "3"]
  tags                  = local.common_tags
}

# -----------------------------------------------------------------------------
# 5. Azure Database for PostgreSQL 16 Flexible Server (Private VNet + ZoneRedundant HA)
# -----------------------------------------------------------------------------
resource "azurerm_private_dns_zone" "postgres" {
  name                = "${local.name_prefix}.postgres.database.azure.com"
  resource_group_name = azurerm_resource_group.cell.name
  tags                = local.common_tags
}

resource "azurerm_private_dns_zone_virtual_network_link" "postgres" {
  name                  = "link-postgres-${local.name_prefix}"
  private_dns_zone_name = azurerm_private_dns_zone.postgres.name
  resource_group_name   = azurerm_resource_group.cell.name
  virtual_network_id    = azurerm_virtual_network.cell.id
}

resource "azurerm_postgresql_flexible_server" "postgres" {
  name                          = "pg-${local.name_prefix}"
  resource_group_name           = azurerm_resource_group.cell.name
  location                      = azurerm_resource_group.cell.location
  version                       = "16"
  zone                          = "1"
  delegated_subnet_id           = azurerm_subnet.postgres.id
  private_dns_zone_id           = azurerm_private_dns_zone.postgres.id
  public_network_access_enabled = false
  administrator_login           = "integrena_admin"
  administrator_password        = var.postgres_admin_password
  sku_name                      = var.postgres_sku_name
  storage_mb                    = 131072
  backup_retention_days         = 35
  geo_redundant_backup_enabled  = true

  high_availability {
    mode                      = "ZoneRedundant"
    standby_availability_zone = "2"
  }

  tags       = local.common_tags
  depends_on = [azurerm_private_dns_zone_virtual_network_link.postgres]
}

resource "azurerm_postgresql_flexible_server_configuration" "require_secure_transport" {
  name      = "require_secure_transport"
  server_id = azurerm_postgresql_flexible_server.postgres.id
  value     = "ON"
}

resource "azurerm_postgresql_flexible_server_configuration" "log_connections" {
  name      = "log_connections"
  server_id = azurerm_postgresql_flexible_server.postgres.id
  value     = "ON"
}

# -----------------------------------------------------------------------------
# 6. Azure Event Hubs (Kafka Wire Protocol API, Private Only, TLS 1.2+)
# -----------------------------------------------------------------------------
resource "azurerm_eventhub_namespace" "storm_bus" {
  name                          = "evhns-${local.name_prefix}"
  location                      = azurerm_resource_group.cell.location
  resource_group_name           = azurerm_resource_group.cell.name
  sku                           = "Premium"
  capacity                      = 1
  minimum_tls_version           = "1.2"
  public_network_access_enabled = false
  local_authentication_enabled  = false
  tags                          = local.common_tags
}

resource "azurerm_eventhub" "outages_realtime" {
  name              = "energy.outages.realtime"
  namespace_id      = azurerm_eventhub_namespace.storm_bus.id
  partition_count   = 16
  message_retention = 7
}

resource "azurerm_private_dns_zone" "eventhub" {
  name                = "privatelink.servicebus.windows.net"
  resource_group_name = azurerm_resource_group.cell.name
  tags                = local.common_tags
}

resource "azurerm_private_dns_zone_virtual_network_link" "eventhub" {
  name                  = "link-evh-${local.name_prefix}"
  private_dns_zone_name = azurerm_private_dns_zone.eventhub.name
  resource_group_name   = azurerm_resource_group.cell.name
  virtual_network_id    = azurerm_virtual_network.cell.id
}

resource "azurerm_private_endpoint" "eventhub" {
  name                = "pe-evh-${local.name_prefix}"
  location            = azurerm_resource_group.cell.location
  resource_group_name = azurerm_resource_group.cell.name
  subnet_id           = azurerm_subnet.private_endpoints.id

  private_service_connection {
    name                           = "psc-evh-${local.name_prefix}"
    private_connection_resource_id = azurerm_eventhub_namespace.storm_bus.id
    subresource_names              = ["namespace"]
    is_manual_connection           = false
  }

  private_dns_zone_group {
    name                 = "evh-dns-zone-group"
    private_dns_zone_ids = [azurerm_private_dns_zone.eventhub.id]
  }

  tags = local.common_tags
}

# -----------------------------------------------------------------------------
# 7. Optional Per-Customer In-Cluster Argo CD Bootstrap
# -----------------------------------------------------------------------------
resource "helm_release" "argocd" {
  count            = var.bootstrap_argocd ? 1 : 0
  name             = "argocd"
  repository       = "https://argoproj.github.io/argo-helm"
  chart            = "argo-cd"
  version          = var.argocd_chart_version
  namespace        = "argocd"
  create_namespace = true
  atomic           = true
  wait             = true
  values           = [file("${path.module}/../../gitops/argocd/argocd-values.yaml")]

  depends_on = [azurerm_kubernetes_cluster_node_pool.workloads]
}
