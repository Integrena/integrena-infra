#!/usr/bin/env bash
set -euo pipefail

# Imports a verified offline air-gap bundle into a utility's private Harbor / Artifactory / Nexus registry,
# preserving exact <repository>:<tag> paths recorded in images/images.manifest.

usage() {
  cat <<'EOF'
Usage: import-to-private-registry.sh --bundle-dir <dir> --target-registry <host/project> [--cosign-pub <pub-key>]
EOF
  exit 2
}

BUNDLE_DIR=""
TARGET_REGISTRY=""
COSIGN_PUB=""

while [[ $# -gt 0 ]]; do
  case "$1" in
    --bundle-dir) BUNDLE_DIR="$2"; shift 2 ;;
    --target-registry) TARGET_REGISTRY="$2"; shift 2 ;;
    --cosign-pub) COSIGN_PUB="$2"; shift 2 ;;
    *) usage ;;
  esac
done

[[ -n "${BUNDLE_DIR}" && -n "${TARGET_REGISTRY}" ]] || usage
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

if [[ -n "${COSIGN_PUB}" ]]; then
  "${SCRIPT_DIR}/verify-signatures.sh" --bundle-dir "${BUNDLE_DIR}" --cosign-pub "${COSIGN_PUB}"
else
  "${SCRIPT_DIR}/verify-signatures.sh" --bundle-dir "${BUNDLE_DIR}"
fi

for bin in helm skopeo; do
  command -v "${bin}" >/dev/null 2>&1 || { echo "ERROR: required binary missing: ${bin}" >&2; exit 1; }
done

MANIFEST_FILE="${BUNDLE_DIR}/images/images.manifest"
[[ -f "${MANIFEST_FILE}" ]] || { echo "ERROR: missing images manifest: ${MANIFEST_FILE}" >&2; exit 1; }

CLEAN_REGISTRY="${TARGET_REGISTRY%/}"

echo "==> Importing OCI container archives into ${CLEAN_REGISTRY} using images.manifest"
while IFS=' ' read -r archive_name target_ref || [[ -n "${archive_name}" ]]; do
  [[ -z "${archive_name}" || "${archive_name}" == \#* ]] && continue
  archive_path="${BUNDLE_DIR}/images/${archive_name}"
  [[ -f "${archive_path}" ]] || { echo "ERROR: archive listed in manifest not found: ${archive_path}" >&2; exit 1; }
  echo "  -> ${target_ref}"
  skopeo copy --all "oci-archive:${archive_path}" "docker://${CLEAN_REGISTRY}/${target_ref}"
done < "${MANIFEST_FILE}"

echo "==> Pushing Helm OCI charts into oci://${CLEAN_REGISTRY}/charts"
shopt -s nullglob
for chart_tgz in "${BUNDLE_DIR}"/charts/*.tgz; do
  helm push "${chart_tgz}" "oci://${CLEAN_REGISTRY}/charts"
done

echo "==> Air-gap import completed cleanly into ${CLEAN_REGISTRY}"
