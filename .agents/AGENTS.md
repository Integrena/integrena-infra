# Integrena Infrastructure — Architectural Standards

1. **100% Cloud-Agnostic App Layer:** `charts/integrena-cell/` MUST deploy identically on AWS EKS, Azure AKS, GCP GKE, Red Hat OpenShift, Rancher RKE2, and Air-Gapped Bare-Metal Kubernetes. Never hardcode cloud-specific annotations or SDK assumptions as mandatory chart requirements.
2. **Restricted Pod Security Standards (NERC CIP):** Every container MUST run `runAsNonRoot: true`, numeric UID >= 1000, `allowPrivilegeEscalation: false`, `readOnlyRootFilesystem: true`, `capabilities.drop: ["ALL"]`, `seccompProfile.type: RuntimeDefault`, `automountServiceAccountToken: false` (unless explicitly required), and explicit CPU/memory requests & limits.
3. **Zero-Trust Bulkhead `NetworkPolicy`:** Enforce default-deny ingress and explicit L3/L4 bulkhead isolation between `storm-outage`, `ami-bulk`, `command-erp`, and `ops-cockpit` pods.
4. **Expand-and-Contract Separation:** Stateful provider bootstraps (`providers/{aws,azure,gcp,onprem}/`) MUST ship and apply before stateless `charts/integrena-cell` releases consume new endpoints.
5. **Air-Gapped & Supply-Chain Integrity:** All images referenced must support digest pinning, Cosign verification, and offline tarball loading via `airgap-bundle/`.
