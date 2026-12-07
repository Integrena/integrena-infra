# Integrena Infrastructure (`integrena-infra`)

**Cloud-Agnostic & Air-Gapped On-Premises Kubernetes Utility Cell Infrastructure**

Owned by Cloud & Platform Security Engineering. Strictly separated from `integrena-core` so enterprise utility security teams can audit infrastructure modules independently without exposing application IP.

## Repository Layout
* `charts/integrena-cell/` — Universal Kubernetes Helm Chart deploying identical pods on **AWS EKS, Azure AKS, GCP GKE, OpenShift, Rancher RKE2, and Air-Gapped Bare-Metal K8s** (`storm-outage-worker`, `ami-bulk-worker`, `command-erp-worker`, `temporal`, `ops-api`, `ops-ui`, `sftpgo`, `polaris`, zero-trust `NetworkPolicy` bulkheads, External Secrets Operator manifests).
* `providers/{aws,azure,gcp,onprem}/` — Thin infrastructure bootstraps provisioning the underlying K8s cluster, HA PostgreSQL 16, Kafka/Redpanda, S3/MinIO WORM object storage, and KMS/Vault.
* `airgap-bundle/` — Offline Cosign-signed OCI image + Helm chart + SBOM tarball packager & verifier for zero-internet utility data centers.
* `shared-services/` — Internal Integrena software factory (OCI container + Helm + private PyPI registry).
