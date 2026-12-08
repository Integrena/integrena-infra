#!/usr/bin/env bash
set -euo pipefail

# Packages OCI images, integrena-cell Helm chart, CycloneDX SBOMs, images.manifest,
# and NUL-safe SHA256SUMS into an offline bundle for zero-internet utility registries.

usage() {
  cat <<'EOF'
Usage: build-bundle.sh --chart-dir <path> --images-file <file> --output-dir <dir> [--cosign-key <key>]

Each non-comment line in --images-file is either:
  <source-image-ref> <target-relative-ref>
or:
  <source-image-ref>   (leading registry host stripped automatically)
EOF
  exit 2
}

CHART_DIR=""
IMAGES_FILE=""
OUTPUT_DIR=""
COSIGN_KEY=""

while [[ $# -gt 0 ]]; do
  case "$1" in
    --chart-dir) CHART_DIR="$2"; shift 2 ;;
    --images-file) IMAGES_FILE="$2"; shift 2 ;;
    --output-dir) OUTPUT_DIR="$2"; shift 2 ;;
    --cosign-key) COSIGN_KEY="$2"; shift 2 ;;
    *) usage ;;
  esac
done

[[ -n "${CHART_DIR}" && -n "${IMAGES_FILE}" && -n "${OUTPUT_DIR}" ]] || usage
[[ -d "${CHART_DIR}" ]] || { echo "ERROR: chart dir not found: ${CHART_DIR}" >&2; exit 1; }
[[ -f "${IMAGES_FILE}" ]] || { echo "ERROR: images file not found: ${IMAGES_FILE}" >&2; exit 1; }

for bin in helm skopeo sha256sum tar; do
  command -v "${bin}" >/dev/null 2>&1 || { echo "ERROR: required binary missing: ${bin}" >&2; exit 1; }
done

mkdir -p "${OUTPUT_DIR}/charts" "${OUTPUT_DIR}/images" "${OUTPUT_DIR}/sbom"
MANIFEST_FILE="${OUTPUT_DIR}/images/images.manifest"
: > "${MANIFEST_FILE}"

echo "==> Packaging Helm chart from ${CHART_DIR}"
helm lint --strict "${CHART_DIR}"
helm package "${CHART_DIR}" --destination "${OUTPUT_DIR}/charts"

echo "==> Exporting OCI images listed in ${IMAGES_FILE}"
while IFS= read -r raw_line || [[ -n "${raw_line}" ]]; do
  line="${raw_line%%#*}"
  # Trim leading/trailing whitespace
  line="$(printf '%s' "${line}" | awk '{$1=$1; print}')"
  [[ -z "${line}" ]] && continue

  read -r source_ref target_ref <<< "${line}"
  if [[ -z "${target_ref:-}" ]]; then
    # Strip leading registry hostname (e.g. docker.io/drakkan/sftpgo:v2.6.6-alpine -> drakkan/sftpgo:v2.6.6-alpine)
    target_ref="${source_ref#*/}"
  fi

  safe_name="$(printf '%s' "${target_ref}" | tr '/:@' '___')"
  archive_name="${safe_name}.tar"

  skopeo copy --all "docker://${source_ref}" "oci-archive:${OUTPUT_DIR}/images/${archive_name}"
  printf '%s %s\n' "${archive_name}" "${target_ref}" >> "${MANIFEST_FILE}"

  if command -v syft >/dev/null 2>&1; then
    syft "oci-archive:${OUTPUT_DIR}/images/${archive_name}" -o "cyclonedx-json=${OUTPUT_DIR}/sbom/${safe_name}.cdx.json"
  fi
done < "${IMAGES_FILE}"

echo "==> Generating deterministic NUL-safe SHA256SUMS manifest"
(
  cd "${OUTPUT_DIR}"
  find charts images sbom -type f -print0 | sort -z | xargs -0 sha256sum > SHA256SUMS
)

if [[ -n "${COSIGN_KEY}" ]]; then
  command -v cosign >/dev/null 2>&1 || { echo "ERROR: cosign required when --cosign-key is set" >&2; exit 1; }
  cosign sign-blob --yes --key "${COSIGN_KEY}" \
    --output-signature "${OUTPUT_DIR}/SHA256SUMS.sig" \
    "${OUTPUT_DIR}/SHA256SUMS"
fi

echo "==> Air-gap bundle ready at ${OUTPUT_DIR}"
