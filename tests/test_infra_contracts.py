"""Static & schema contract tests for integrena-infra (SRP invariant per test)."""

from __future__ import annotations

import json
import re
from pathlib import Path

import jsonschema
import pytest
import yaml

REPO_ROOT = Path(__file__).resolve().parents[1]
CHART_DIR = REPO_ROOT / "charts" / "integrena-cell"
PROVIDERS_DIR = REPO_ROOT / "providers"
ARGOCD_DIR = REPO_ROOT / "gitops" / "argocd"
AIRGAP_DIR = REPO_ROOT / "airgap-bundle"


def _deep_merge(base: dict[str, object], override: dict[str, object]) -> dict[str, object]:
    merged: dict[str, object] = dict(base)
    for key, value in override.items():
        existing = merged.get(key)
        if isinstance(value, dict) and isinstance(existing, dict):
            merged[key] = _deep_merge(existing, value)
        else:
            merged[key] = value
    return merged


def _load_schema() -> dict[str, object]:
    loaded: object = json.loads((CHART_DIR / "values.schema.json").read_text(encoding="utf-8"))
    assert isinstance(loaded, dict)
    return loaded


def _load_base_values() -> dict[str, object]:
    loaded: object = yaml.safe_load((CHART_DIR / "values.yaml").read_text(encoding="utf-8"))
    assert isinstance(loaded, dict)
    return loaded


@pytest.mark.parametrize("profile_name", ["dev-values.yaml", "prod-values.yaml", "onprem-values.yaml"])
def test_helm_values_profiles_conform_to_strict_json_schema(profile_name: str) -> None:
    schema = _load_schema()
    base = _load_base_values()
    override: object = yaml.safe_load((CHART_DIR / "ci" / profile_name).read_text(encoding="utf-8"))
    assert isinstance(override, dict)
    merged = _deep_merge(base, override)
    jsonschema.validate(instance=merged, schema=schema)


@pytest.mark.parametrize(
    ("override",),
    [
        ({"security": {"runAsNonRoot": False}},),
        ({"security": {"runAsUser": 500}},),
        ({"api": {"image": {"tag": "latest"}}},),
        ({"api": {"image": {"digest": "sha256:not-hex"}}},),
    ],
    ids=["root-user", "low-uid", "mutable-latest-tag", "invalid-sha256-digest"],
)
def test_helm_schema_rejects_insecure_override(override: dict[str, object]) -> None:
    schema = _load_schema()
    base = _load_base_values()
    merged = _deep_merge(base, override)
    with pytest.raises(jsonschema.ValidationError):
        jsonschema.validate(instance=merged, schema=schema)


def test_dev_values_avoids_single_replica_pdb_deadlock() -> None:
    dev_values: object = yaml.safe_load((CHART_DIR / "ci" / "dev-values.yaml").read_text(encoding="utf-8"))
    assert isinstance(dev_values, dict)
    api_cfg = dev_values["api"]
    web_cfg = dev_values["web"]
    workers_cfg = dev_values["workers"]
    assert isinstance(api_cfg, dict) and api_cfg["minAvailable"] == 0
    assert isinstance(web_cfg, dict) and web_cfg["minAvailable"] == 0
    assert isinstance(workers_cfg, dict)
    for pool in ("stormOutage", "amiBulk", "commandErp"):
        pool_cfg = workers_cfg[pool]
        assert isinstance(pool_cfg, dict) and pool_cfg["minAvailable"] == 0


def test_default_authz_manifest_is_valid_json_matching_core_loader() -> None:
    base = _load_base_values()
    authz_cfg = base["authzManifest"]
    assert isinstance(authz_cfg, dict)
    raw_content = authz_cfg["content"]
    assert isinstance(raw_content, str)
    parsed: object = json.loads(raw_content)
    assert isinstance(parsed, dict)
    org_units = parsed.get("org_units")
    assert isinstance(org_units, list) and len(org_units) >= 1
    first = org_units[0]
    assert isinstance(first, dict)
    assert first["org_unit_id"] == "opco_root"
    assert first["level"] == "OPERATING_COMPANY"
    assert first["hierarchy_path"] == "opco_root"

    cm_tpl = (CHART_DIR / "templates" / "authz-manifest-configmap.yaml").read_text(encoding="utf-8")
    helpers_tpl = (CHART_DIR / "templates" / "_helpers.tpl").read_text(encoding="utf-8")
    assert "manifest.json:" in cm_tpl
    assert "/etc/integrena/authz/manifest.json" in helpers_tpl


def test_optional_components_bind_dedicated_service_accounts() -> None:
    opt_tpl = (CHART_DIR / "templates" / "optional-components.yaml").read_text(encoding="utf-8")
    sa_tpl = (CHART_DIR / "templates" / "serviceaccounts.yaml").read_text(encoding="utf-8")
    assert "serviceAccountName: {{ .Release.Name }}-sftpgo" in opt_tpl
    assert "serviceAccountName: {{ .Release.Name }}-polaris" in opt_tpl
    assert '"sftpgo"' in sa_tpl
    assert '"polaris"' in sa_tpl


def test_network_policy_template_has_zero_peerless_egress_rules() -> None:
    netpol_tpl = (CHART_DIR / "templates" / "network-policy-bulkhead.yaml").read_text(encoding="utf-8")
    assert "\n    - ports:\n" not in netpol_tpl, "Peerless egress rule ('- ports:' without 'to:') is prohibited"
    assert "bulkhead-sftpgo" in netpol_tpl
    assert "bulkhead-polaris" in netpol_tpl
    assert "bulkhead-hes-vendors" in netpol_tpl
    assert ".Values.observability.serviceMonitor.enabled" in netpol_tpl
    assert "port: 9098" in netpol_tpl


@pytest.mark.parametrize("provider", ["aws", "azure", "gcp", "onprem"])
def test_opentofu_provider_modules_expose_standardized_contract(provider: str) -> None:
    provider_dir = PROVIDERS_DIR / provider
    for filename in ("versions.tf", "variables.tf", "main.tf", "outputs.tf"):
        assert (provider_dir / filename).is_file(), f"Missing {provider}/{filename}"

    outputs_hcl = (provider_dir / "outputs.tf").read_text(encoding="utf-8")
    for required_output in ("cell_endpoints", "secret_store_config", "argocd_bootstrap_info"):
        pattern = rf'output\s+"{required_output}"\s*\{{'
        assert re.search(pattern, outputs_hcl), f"{provider}/outputs.tf missing output '{required_output}'"

    for endpoint_key in (
        "cluster_name",
        "postgres_host",
        "postgres_port",
        "kafka_bootstrap_servers",
        "object_store_scheme",
        "object_store_endpoint",
        "object_store_bucket",
        "object_store_allow_http",
    ):
        assert endpoint_key in outputs_hcl, f"{provider}/outputs.tf missing cell_endpoints.{endpoint_key}"


def test_aws_provider_hardening_controls() -> None:
    aws_hcl = (PROVIDERS_DIR / "aws" / "main.tf").read_text(encoding="utf-8")
    for token in (
        'resource "aws_route_table" "private"',
        'resource "aws_vpc_endpoint" "s3"',
        'resource "aws_eks_node_group" "cell"',
        'resource "aws_launch_template" "eks_nodes"',
        'http_tokens                 = "required"',
        'resource "aws_iam_openid_connect_provider" "eks"',
        'resource "aws_iam_role" "eso"',
        'resource "aws_iam_role" "ami_bulk"',
        'resource "aws_iam_role" "api_readonly"',
        'resource "aws_s3_bucket_logging" "data"',
        'resource "aws_s3_bucket_policy" "data"',
        "logs.${var.aws_region}.amazonaws.com",
        "performance_insights_enabled        = true",
        "client_authentication {",
        "iam = true",
        "depends_on = [aws_eks_node_group.cell]",
    ):
        assert token in aws_hcl, f"AWS provider missing hardening requirement: {token}"


def test_azure_provider_hardening_controls() -> None:
    azure_hcl = (PROVIDERS_DIR / "azure" / "main.tf").read_text(encoding="utf-8")
    for token in (
        'resource "azurerm_kubernetes_cluster_node_pool" "workloads"',
        'resource "azurerm_private_endpoint" "key_vault"',
        'resource "azurerm_private_endpoint" "storage_blob"',
        'resource "azurerm_private_endpoint" "eventhub"',
        'sku                           = "Premium"',
        "privatelink.vaultcore.azure.net",
        "privatelink.blob.core.windows.net",
        "privatelink.servicebus.windows.net",
        "private_dns_zone_group",
        "infrastructure_encryption_enabled = true",
        'standby_availability_zone = "2"',
        'name      = "require_secure_transport"',
        "depends_on = [azurerm_kubernetes_cluster_node_pool.workloads]",
    ):
        assert token in azure_hcl, f"Azure provider missing hardening requirement: {token}"


def test_gcp_provider_hardening_controls() -> None:
    gcp_hcl = (PROVIDERS_DIR / "gcp" / "main.tf").read_text(encoding="utf-8")
    for token in (
        'resource "google_container_node_pool" "workloads"',
        "boot_disk_kms_key = google_kms_crypto_key.cell.id",
        'resource "google_service_networking_connection" "private_vpc_connection"',
        'resource "google_service_account" "eso"',
        'resource "google_service_account" "ami_bulk"',
        'resource "google_service_account" "api_readonly"',
        "roles/iam.workloadIdentityUser",
        "ip_allocation_policy {}",
        'mode = "GKE_METADATA"',
        "enable_secure_boot          = true",
        "depends_on = [google_service_networking_connection.private_vpc_connection]",
        "depends_on = [google_container_node_pool.workloads]",
    ):
        assert token in gcp_hcl, f"GCP provider missing hardening requirement: {token}"


def test_onprem_reference_cr_manifests_match_outputs() -> None:
    manifests_dir = PROVIDERS_DIR / "onprem" / "manifests"
    expected_files = (
        "postgres-cluster.yaml",
        "kafka-cluster.yaml",
        "minio-tenant.yaml",
        "cluster-secret-store.yaml",
    )
    for filename in expected_files:
        path = manifests_dir / filename
        assert path.is_file(), f"Missing On-Prem CR manifest: {filename}"
        docs = list(yaml.safe_load_all(path.read_text(encoding="utf-8")))
        assert len(docs) >= 1 and all(isinstance(d, dict) for d in docs)

    pg_raw = (manifests_dir / "postgres-cluster.yaml").read_text(encoding="utf-8")
    kafka_raw = (manifests_dir / "kafka-cluster.yaml").read_text(encoding="utf-8")
    minio_raw = (manifests_dir / "minio-tenant.yaml").read_text(encoding="utf-8")
    eso_raw = (manifests_dir / "cluster-secret-store.yaml").read_text(encoding="utf-8")
    assert "name: integrena-pg" in pg_raw
    assert "name: integrena-kafka" in kafka_raw
    assert "integrena-worm-data" in minio_raw
    assert "name: utility-secret-store" in eso_raw


@pytest.mark.parametrize(
    "filename",
    ["appproject-cell.yaml", "application-cell.yaml", "applicationset-multi-env.yaml"],
)
def test_argocd_manifests_target_local_cluster_only(filename: str) -> None:
    raw = (ARGOCD_DIR / filename).read_text(encoding="utf-8")
    doc: object = yaml.safe_load(raw)
    assert isinstance(doc, dict)
    assert doc["apiVersion"] == "argoproj.io/v1alpha1"
    assert "https://kubernetes.default.svc" in raw


def test_argocd_application_scopes_replica_ignore_to_storm_worker() -> None:
    app_raw = (ARGOCD_DIR / "application-cell.yaml").read_text(encoding="utf-8")
    appset_raw = (ARGOCD_DIR / "applicationset-multi-env.yaml").read_text(encoding="utf-8")
    assert "name: integrena-cell-storm-outage-worker" in app_raw
    assert 'name: "integrena-cell-{{.env}}-storm-outage-worker"' in appset_raw


def test_argocd_values_enforce_restricted_pss() -> None:
    argocd_values: object = yaml.safe_load((ARGOCD_DIR / "argocd-values.yaml").read_text(encoding="utf-8"))
    assert isinstance(argocd_values, dict)
    for component in ("server", "repoServer", "controller", "applicationSet", "redis", "notifications"):
        section = argocd_values[component]
        assert isinstance(section, dict)
        sec_ctx = section["containerSecurityContext"]
        assert isinstance(sec_ctx, dict)
        assert sec_ctx["allowPrivilegeEscalation"] is False
        assert sec_ctx["readOnlyRootFilesystem"] is True
        assert sec_ctx["capabilities"]["drop"] == ["ALL"]

    server = argocd_values["server"]
    assert isinstance(server, dict)
    assert server["service"]["type"] == "ClusterIP"


def test_argocd_rbac_forbids_wildcard_application_delete() -> None:
    argocd_values: object = yaml.safe_load((ARGOCD_DIR / "argocd-values.yaml").read_text(encoding="utf-8"))
    assert isinstance(argocd_values, dict)
    configs = argocd_values["configs"]
    assert isinstance(configs, dict)
    assert configs["cm"]["admin.enabled"] == "false"
    assert configs["cm"]["exec.enabled"] == "false"
    rbac_csv = configs["rbac"]["policy.csv"]
    assert isinstance(rbac_csv, str)
    assert "applications, *," not in rbac_csv


@pytest.mark.parametrize(
    "script_name",
    ["build-bundle.sh", "verify-signatures.sh", "import-to-private-registry.sh"],
)
def test_airgap_scripts_enforce_strict_bash_mode(script_name: str) -> None:
    content = (AIRGAP_DIR / script_name).read_text(encoding="utf-8")
    assert content.startswith("#!/usr/bin/env bash\n")
    assert "set -euo pipefail" in content


def test_airgap_scripts_preserve_image_manifest() -> None:
    build_sh = (AIRGAP_DIR / "build-bundle.sh").read_text(encoding="utf-8")
    import_sh = (AIRGAP_DIR / "import-to-private-registry.sh").read_text(encoding="utf-8")
    assert "images.manifest" in build_sh
    assert "images.manifest" in import_sh
    assert (AIRGAP_DIR / "images.txt.example").is_file()


def test_airgap_build_uses_nul_safe_checksums() -> None:
    build_sh = (AIRGAP_DIR / "build-bundle.sh").read_text(encoding="utf-8")
    assert "-print0 | sort -z | xargs -0 sha256sum" in build_sh
