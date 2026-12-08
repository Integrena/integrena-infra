# Integrena Infrastructure (`integrena-infra`)

**Cloud-Agnostic & Air-Gapped On-Premises Kubernetes Utility Cell Infrastructure (Managed BYOC GOLD Standard)**

Owned and operated by Integrena Cloud & Platform Security Engineering. Strictly separated from `integrena-core` so utility InfoSec teams can audit infrastructure modules independently without exposing application IP.

## Managed BYOC Operating Model & 2-Layer Topology

```mermaid
flowchart LR
  subgraph IntegrenaOps["Integrena Engineering (GitHub Org)"]
    CoreRepo["integrena-core<br/>Signed OCI Images"]
    InfraRepo["integrena-infra<br/>OpenTofu + integrena-cell OCI Chart"]
    CustRepo["utility-&lt;customer&gt;<br/>Config-Only Values &amp; Pins"]
    GHA["GitHub Actions (OIDC)<br/>Layer 1 OpenTofu Runner"]
  end

  subgraph CustomerVPC["Customer Private Cloud / Air-Gapped Datacenter (Data Never Leaves)"]
    subgraph Layer1["Layer 1 — Stateful Cloud Infra (OpenTofu)"]
      K8s["Private EKS / AKS / GKE / On-Prem K8s"]
      PG["HA PostgreSQL 16 + PITR"]
      Kafka["TLS Kafka / Event Hubs"]
      Obj["WORM Object Lock Storage"]
      KMS["KMS / Key Vault / OpenBao"]
    end

    subgraph Layer2["Layer 2 — Stateless Utility Cell (Pull-Only GitOps)"]
      Argo["In-Cluster Argo CD<br/>(Pull-Only, Zero Inbound API Port)"]
      ESO["Wave -2: ExternalSecrets"]
      Mig["Wave -1: Alembic PreSync Job"]
      Work["Wave 1-3: API, Web, Storm/AMI/ERP Bulkheads"]
    end
  end

  GHA -- "Short-Lived OIDC AssumeRole" --> Layer1
  Argo -- "HTTPS Pull (Read-Only Deploy Key)" --> CustRepo
  Argo -- "OCI Chart Pull" --> InfraRepo
  Argo --> ESO --> Mig --> Work
  Work --> PG
  Work --> Kafka
  Work --> Obj
  ESO --> KMS
```

### Architecture Layers
1. **Layer 1 — Stateful Cloud Infrastructure (`providers/{aws,azure,gcp,onprem}/`, OpenTofu HCL):**
   - Runs via GitHub Actions assuming the customer-provided scoped IAM/cloud role (OIDC federation, zero static keys).
   - Provisions private-only VPC/VNet, K8s cluster + worker node pools (EKS/AKS/GKE/On-Prem), HA PostgreSQL 16 + PITR, TLS Kafka/Event Hubs, S3/Blob/MinIO WORM Object Lock, KMS/Key Vault/OpenBao, IRSA/Workload Identity, and bootstraps **Per-Customer In-Cluster Argo CD**.
   - Every provider exports the exact same standardized outputs (`cell_endpoints`, `secret_store_config`, `argocd_bootstrap_info`).
2. **Layer 2 — Stateless Utility Cell GitOps (`charts/integrena-cell/` + `gitops/argocd/`, Helm v3 OCI + Argo CD):**
   - Per-Customer In-Cluster **pull-only** Argo CD (zero inbound K8s API ports, 1-customer blast radius, full Argo CD Web UI for Sync, Diff, Promote, and one-click Rollback).
   - Universal `integrena-cell` Helm chart deploys identical Restricted PSS pods (`api`, `web`, `storm-outage-worker` with HPA/KEDA, `ami-bulk-worker`, `command-erp-worker`, `db-migrator` PreSync hook, ESO `ExternalSecret`s, Zero-Trust default-deny `NetworkPolicy` bulkheads, optional `sftpgo`, `polaris`, and Prometheus `ServiceMonitor`/`PrometheusRule`).

## Multi-Cloud & On-Premises Mapping Matrix

| Capability | AWS (`providers/aws`) | Azure (`providers/azure`) | GCP (`providers/gcp`) | On-Prem / Air-Gap (`providers/onprem`) |
|---|---|---|---|---|
| **Private K8s** | Private EKS + Managed Node Group (IMDSv2) | Private AKS + User Workload Node Pool | Private GKE + Shielded Workload Pool | OpenShift / RKE2 / K8s + Restricted PSS |
| **HA PostgreSQL 16** | RDS Multi-AZ + KMS + PITR 35d + Perf Insights | PostgreSQL Flexible Server (ZoneRedundant + TLS) | Cloud SQL Regional HA + Private Service Access | CloudNativePG Operator (`Cluster` CR) |
| **Storm Event Bus** | Amazon MSK (TLS 9094, KMS) | Event Hubs Kafka API (Private, TLS 1.2+) | Managed Kafka / Private Kafka Endpoint | Strimzi KRaft Operator (`Kafka` CR, TLS 9093) |
| **WORM Object Lock** | S3 Object Lock + SSE-KMS + Access Logs | ADLS Gen2 Immutability + Private Endpoint | GCS Bucket Lock + CMEK + Uniform Access | MinIO Operator (`Tenant` CR, Object Lock) |
| **Secrets / KMS** | AWS KMS CMK + Secrets Manager + IRSA | Key Vault (Private Endpoint + RBAC) + Workload ID | Cloud KMS CMEK + Secret Manager + Workload ID | OpenBao HA (Raft) + ESO `ClusterSecretStore` |
| **GitOps Delivery** | In-Cluster Pull-Only Argo CD | In-Cluster Pull-Only Argo CD | In-Cluster Pull-Only Argo CD | In-Cluster Pull-Only Argo CD + Air-Gap Mirror |

## Repository Layout
* `charts/integrena-cell/` — Universal SemVer OCI Helm chart + strict `values.schema.json` + `helm-unittest` suites + `ci/{dev,prod,onprem}-values.yaml`.
* `gitops/argocd/` — Hardened Per-Customer In-Cluster Argo CD values, `AppProject`, `Application`, and multi-env `ApplicationSet` templates.
* `providers/{aws,azure,gcp,onprem}/` — Standardized OpenTofu (`>= 1.8.0`) provider modules + On-Prem CR reference manifests (`providers/onprem/manifests/`).
* `airgap-bundle/` — Offline Cosign-signed OCI image + Helm chart + CycloneDX SBOM + `images.manifest` packager, verifier, and private-registry importer.
* `tests/` — Static & schema contract tests (`pytest tests/test_infra_contracts.py`).
