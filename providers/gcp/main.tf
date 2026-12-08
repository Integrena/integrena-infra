locals {
  name_prefix = "integrena-${var.utility_id}-${var.env}"
  common_labels = merge(
    {
      integrena_utility_id = var.utility_id
      integrena_env        = var.env
      managed_by           = "opentofu"
    },
    var.labels
  )
}

# -----------------------------------------------------------------------------
# 1. Private VPC, Subnet & Private Service Access Peering (Cloud SQL Private IP)
# -----------------------------------------------------------------------------
resource "google_compute_network" "cell" {
  name                    = "${local.name_prefix}-vpc"
  project                 = var.project_id
  auto_create_subnetworks = false
}

resource "google_compute_subnetwork" "gke" {
  name                     = "${local.name_prefix}-gke-subnet"
  project                  = var.project_id
  region                   = var.region
  network                  = google_compute_network.cell.id
  ip_cidr_range            = var.subnet_cidr
  private_ip_google_access = true

  log_config {
    aggregation_interval = "INTERVAL_5_SEC"
    flow_sampling        = 0.5
    metadata             = "INCLUDE_ALL_METADATA"
  }
}

resource "google_compute_global_address" "private_service_range" {
  name          = "${local.name_prefix}-psa-range"
  project       = var.project_id
  purpose       = "VPC_PEERING"
  address_type  = "INTERNAL"
  prefix_length = 16
  network       = google_compute_network.cell.id
}

resource "google_service_networking_connection" "private_vpc_connection" {
  network                 = google_compute_network.cell.id
  service                 = "servicenetworking.googleapis.com"
  reserved_peering_ranges = [google_compute_global_address.private_service_range.name]
}

# -----------------------------------------------------------------------------
# 2. Cloud KMS Customer-Managed Encryption Key (90-day rotation)
# -----------------------------------------------------------------------------
resource "google_kms_key_ring" "cell" {
  name     = "${local.name_prefix}-keyring"
  project  = var.project_id
  location = var.region
}

resource "google_kms_crypto_key" "cell" {
  name            = "${local.name_prefix}-cmek"
  key_ring        = google_kms_key_ring.cell.id
  rotation_period = "7776000s" # 90 days

  lifecycle {
    prevent_destroy = true
  }
}

# -----------------------------------------------------------------------------
# 3. GCS Medallion Bucket (WORM Bucket Lock + CMEK + Uniform Access + No Public)
# -----------------------------------------------------------------------------
resource "google_storage_bucket" "data" {
  name                        = "${local.name_prefix}-data-${var.project_id}"
  project                     = var.project_id
  location                    = var.region
  uniform_bucket_level_access = true
  public_access_prevention    = "enforced"
  force_destroy               = false

  versioning {
    enabled = true
  }

  encryption {
    default_kms_key_name = google_kms_crypto_key.cell.id
  }

  retention_policy {
    is_locked        = true
    retention_period = var.worm_retention_seconds
  }

  labels = local.common_labels
}

# -----------------------------------------------------------------------------
# 4. Private GKE Cluster + Shielded Workload Node Pool
# -----------------------------------------------------------------------------
resource "google_service_account" "gke_nodes" {
  account_id   = substr(replace("${local.name_prefix}-nodes", "_", "-"), 0, 28)
  display_name = "Least-privilege GKE node SA for ${local.name_prefix}"
  project      = var.project_id
}

resource "google_container_cluster" "cell" {
  name                     = "${local.name_prefix}-gke"
  project                  = var.project_id
  location                 = var.region
  network                  = google_compute_network.cell.id
  subnetwork               = google_compute_subnetwork.gke.id
  remove_default_node_pool = true
  initial_node_count       = 1
  enable_shielded_nodes    = true
  datapath_provider        = "ADVANCED_DATAPATH"

  ip_allocation_policy {}

  release_channel {
    channel = "REGULAR"
  }

  private_cluster_config {
    enable_private_nodes    = true
    enable_private_endpoint = true
    master_ipv4_cidr_block  = var.master_ipv4_cidr_block
  }

  master_authorized_networks_config {
    cidr_blocks {
      cidr_block   = var.subnet_cidr
      display_name = "private-cell-subnet"
    }
  }

  workload_identity_config {
    workload_pool = "${var.project_id}.svc.id.goog"
  }

  database_encryption {
    state    = "ENCRYPTED"
    key_name = google_kms_crypto_key.cell.id
  }

  resource_labels = local.common_labels
}

resource "google_container_node_pool" "workloads" {
  name       = "workloads"
  project    = var.project_id
  location   = var.region
  cluster    = google_container_cluster.cell.name
  node_count = 1

  autoscaling {
    min_node_count = 1
    max_node_count = 5
  }

  management {
    auto_repair  = true
    auto_upgrade = true
  }

  node_config {
    machine_type      = var.gke_node_machine_type
    boot_disk_kms_key = google_kms_crypto_key.cell.id
    service_account   = google_service_account.gke_nodes.email
    oauth_scopes      = ["https://www.googleapis.com/auth/cloud-platform"]

    shielded_instance_config {
      enable_secure_boot          = true
      enable_integrity_monitoring = true
    }

    workload_metadata_config {
      mode = "GKE_METADATA"
    }

    metadata = {
      disable-legacy-endpoints = "true"
    }

    labels = local.common_labels
  }
}

# Least-Privilege GKE Workload Identity Service Accounts (ESO, AMI Bulk, API Read-Only)
resource "google_service_account" "eso" {
  account_id   = trim(substr(replace("ig-${var.utility_id}-${var.env}-eso", "_", "-"), 0, 28), "-")
  display_name = "ESO Secret Manager reader for ${local.name_prefix}"
  project      = var.project_id
}

resource "google_service_account_iam_member" "eso_workload_identity" {
  service_account_id = google_service_account.eso.name
  role               = "roles/iam.workloadIdentityUser"
  member             = "serviceAccount:${var.project_id}.svc.id.goog[external-secrets/external-secrets]"
}

resource "google_project_iam_member" "eso_secret_accessor" {
  project = var.project_id
  role    = "roles/secretmanager.secretAccessor"
  member  = "serviceAccount:${google_service_account.eso.email}"
}

resource "google_service_account" "ami_bulk" {
  account_id   = trim(substr(replace("ig-${var.utility_id}-${var.env}-ami", "_", "-"), 0, 28), "-")
  display_name = "AMI Bulk GCS writer for ${local.name_prefix}"
  project      = var.project_id
}

resource "google_service_account_iam_member" "ami_bulk_workload_identity" {
  service_account_id = google_service_account.ami_bulk.name
  role               = "roles/iam.workloadIdentityUser"
  member             = "serviceAccount:${var.project_id}.svc.id.goog[${var.cell_namespace}/${var.cell_release_name}-ami-bulk]"
}

resource "google_storage_bucket_iam_member" "ami_bulk_bucket" {
  bucket = google_storage_bucket.data.name
  role   = "roles/storage.objectUser"
  member = "serviceAccount:${google_service_account.ami_bulk.email}"
}

resource "google_kms_crypto_key_iam_member" "ami_bulk_kms" {
  crypto_key_id = google_kms_crypto_key.cell.id
  role          = "roles/cloudkms.cryptoKeyEncrypterDecrypter"
  member        = "serviceAccount:${google_service_account.ami_bulk.email}"
}

resource "google_service_account" "api_readonly" {
  account_id   = trim(substr(replace("ig-${var.utility_id}-${var.env}-api", "_", "-"), 0, 28), "-")
  display_name = "Ops API GCS quarantine reader for ${local.name_prefix}"
  project      = var.project_id
}

resource "google_service_account_iam_member" "api_readonly_workload_identity" {
  service_account_id = google_service_account.api_readonly.name
  role               = "roles/iam.workloadIdentityUser"
  member             = "serviceAccount:${var.project_id}.svc.id.goog[${var.cell_namespace}/${var.cell_release_name}-api]"
}

resource "google_storage_bucket_iam_member" "api_readonly_bucket" {
  bucket = google_storage_bucket.data.name
  role   = "roles/storage.objectViewer"
  member = "serviceAccount:${google_service_account.api_readonly.email}"
}

resource "google_kms_crypto_key_iam_member" "api_readonly_kms" {
  crypto_key_id = google_kms_crypto_key.cell.id
  role          = "roles/cloudkms.cryptoKeyDecrypter"
  member        = "serviceAccount:${google_service_account.api_readonly.email}"
}

# -----------------------------------------------------------------------------
# 5. Cloud SQL PostgreSQL 16 HA (Private IP Only, TLS Required, PITR, CMEK)
# -----------------------------------------------------------------------------
resource "google_sql_database_instance" "postgres" {
  name                = "${local.name_prefix}-pg16"
  project             = var.project_id
  region              = var.region
  database_version    = "POSTGRES_16"
  encryption_key_name = google_kms_crypto_key.cell.id
  deletion_protection = true

  settings {
    tier              = "db-custom-4-16384"
    availability_type = "REGIONAL"
    disk_autoresize   = true

    ip_configuration {
      ipv4_enabled    = false
      private_network = google_compute_network.cell.id
      ssl_mode        = "ENCRYPTED_ONLY"
    }

    backup_configuration {
      enabled                        = true
      point_in_time_recovery_enabled = true
      transaction_log_retention_days = 7
      backup_retention_settings {
        retained_backups = 35
      }
    }

    database_flags {
      name  = "log_connections"
      value = "on"
    }

    database_flags {
      name  = "log_disconnections"
      value = "on"
    }

    database_flags {
      name  = "log_checkpoints"
      value = "on"
    }

    database_flags {
      name  = "log_lock_waits"
      value = "on"
    }

    database_flags {
      name  = "log_min_duration_statement"
      value = "1000"
    }

    user_labels = local.common_labels
  }

  depends_on = [google_service_networking_connection.private_vpc_connection]
}

resource "google_sql_database" "integrena" {
  name     = "integrena"
  project  = var.project_id
  instance = google_sql_database_instance.postgres.name
}

# -----------------------------------------------------------------------------
# 6. Optional Per-Customer In-Cluster Argo CD Bootstrap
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

  depends_on = [google_container_node_pool.workloads]
}
