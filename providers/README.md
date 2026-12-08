# OpenTofu Provider Modules (`providers/`)

Every provider module in this directory provisions **Layer 1 (Stateful Cloud Infrastructure)** inside the customer's private account/subscription/project or on-premises Kubernetes cluster, and exports the exact same cloud-agnostic output contract consumed by `charts/integrena-cell`:

- `cell_endpoints`: `{ cluster_name, postgres_host, postgres_port, kafka_bootstrap_servers, object_store_endpoint, object_store_bucket, object_store_allow_http }`
- `secret_store_config`: External Secrets Operator (`ClusterSecretStore`) configuration
- `argocd_bootstrap_info`: Per-Customer In-Cluster Argo CD status

## Customer Onboarding Access Model (Short-Lived OIDC — Zero Static Keys)

In the Managed BYOC operating model, **Integrena operates deployments** while **the customer retains full ownership of their cloud account and data**:

1. **AWS:** Customer creates an IAM OIDC Identity Provider for `https://token.actions.githubusercontent.com` and grants a scoped deployment role (restricted by `sub: repo:Integrena/utility-<customer>:*`) that GitHub Actions assumes via `aws-actions/configure-aws-credentials`.
2. **Azure:** Customer creates a User-Assigned Managed Identity or App Registration with a Federated Identity Credential scoped to `repo:Integrena/utility-<customer>:environment:prod` and assigns Contributor + User Access Administrator strictly on the dedicated Utility Cell Resource Group.
3. **GCP:** Customer configures Workload Identity Federation scoped to `Integrena/utility-<customer>` bound to a dedicated Terraform Service Account inside the Utility Cell GCP Project.
4. **On-Premises / Air-Gapped:** Customer provides an internal bastion / runner kubeconfig (or imports our signed `airgap-bundle/` tarball into private Harbor/Artifactory/Nexus) and applies `providers/onprem/` + `providers/onprem/manifests/`.

## Example Usage (from `utility-<customer>/infra/main.tf`)

### AWS
```hcl
module "cell_infra" {
  source = "git::https://github.com/Integrena/integrena-infra.git//providers/aws?ref=v0.2.0"

  utility_id         = "acme-power"
  env                = "prod"
  aws_region         = "us-east-1"
  availability_zones = ["us-east-1a", "us-east-1b", "us-east-1c"]
  bootstrap_argocd   = true
}
```

### Azure
```hcl
module "cell_infra" {
  source = "git::https://github.com/Integrena/integrena-infra.git//providers/azure?ref=v0.2.0"

  utility_id              = "acme-power"
  env                     = "prod"
  location                = "eastus2"
  postgres_admin_password = var.ephemeral_pg_password
  bootstrap_argocd        = true
}
```

### GCP
```hcl
module "cell_infra" {
  source = "git::https://github.com/Integrena/integrena-infra.git//providers/gcp?ref=v0.2.0"

  project_id       = "acme-power-integrena-prod"
  utility_id       = "acme-power"
  env              = "prod"
  region           = "us-central1"
  bootstrap_argocd = true
}
```

### On-Premises / Air-Gapped Kubernetes
```hcl
module "cell_infra" {
  source = "git::https://github.com/Integrena/integrena-infra.git//providers/onprem?ref=v0.2.0"

  utility_id           = "state-discom"
  env                  = "prod"
  cluster_name         = "dc1-rke2-prod"
  helm_registry_mirror = "oci://harbor.utility.local/integrena/charts"
  bootstrap_argocd     = true
}
```
After operators install into `integrena-platform`, apply the reference Custom Resources in `providers/onprem/manifests/` (`postgres-cluster.yaml`, `kafka-cluster.yaml`, `minio-tenant.yaml`, `cluster-secret-store.yaml`) to instantiate the exact endpoints exported by `providers/onprem/outputs.tf`.
