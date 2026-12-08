# Per-Customer In-Cluster Argo CD GitOps (Managed BYOC GOLD Standard)

Every utility cluster runs its **own isolated, pull-only Argo CD instance** inside the customer's private VPC/K8s cluster — **zero inbound Kubernetes API ports** and **zero cross-customer admin credentials**.

## How Integrena's Infra Team Operates From the UI
1. **Access:** Connect privately via customer VPN / AWS SSM port-forward / private SSO Ingress (`kubectl port-forward svc/argocd-server -n argocd 8443:443`) and sign in via OIDC SSO (`integrena-ops` role).
2. **Sync Waves (Guaranteed Ordering):**
   - `Wave -2`: External Secrets Operator (`ExternalSecret` sync from AWS Secrets Manager / Azure Key Vault / GCP Secret Manager / OpenBao)
   - `Wave -1` (`PreSync` Hook): Alembic DB Migration Job (`integrena-db-migrator`)
   - `Wave 0`: Optional platform add-ons (`SFTPGo`, `Polaris Iceberg Catalog`)
   - `Wave 1`: `api`, `storm-outage-worker`, `ami-bulk-worker`, `command-erp-worker`
   - `Wave 2`: `web` (Operations Cockpit UI)
   - `Wave 3`: `Ingress` (Internal TLS routing `/api` → `api:8000`, `/` → `web:8080`)
3. **Promotion & Rollback:**
   - `dev`: Auto-sync enabled (`automated.prune: true`, `selfHeal: true`).
   - `qa` & `prod`: Manual UI Sync gate — infra engineer reviews live **App Diff** in the Argo CD UI and clicks **Sync** (or **History and Rollback** for one-click recovery).
4. **Stateful Safety:** OpenTofu (`providers/{aws,azure,gcp,onprem}`) owns stateful cloud databases, Kafka clusters, and S3/Blob WORM buckets. Argo CD **cannot** touch or delete stateful cloud infrastructure.
