# Provider Bootstraps (Cloud & Air-Gapped On-Prem)

Each subdirectory provisions the underlying stateful dependencies for a single isolated Utility Cell:
* `aws/` — Private VPC, EKS, RDS PostgreSQL 16 HA, MSK Kafka, S3 WORM + CRR, KMS CMK, ESO IAM
* `azure/` — Private VNet, AKS, PostgreSQL Flexible HA, Event Hubs (Kafka), Blob/ADLS, Key Vault, ESO
* `gcp/` — Private VPC, GKE, Cloud SQL PostgreSQL 16 HA, Managed Kafka, GCS, Secret Manager, ESO
* `onprem/` — Air-gapped K8s Operator stack: CloudNativePG, Strimzi/Redpanda, MinIO WORM, OpenBao/Vault, Keycloak, Altinity ClickHouse Operator
