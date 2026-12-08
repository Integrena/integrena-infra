#!/usr/bin/env bash
set -euo pipefail

# Verifies SHA-256 checksums and optional Cosign detached signature before offline import.

usage() {
  cat <<'EOF'
Usage: verify-signatures.sh --bundle-dir <dir> [--cosign-pub <pub-key>]
EOF
  exit 2
}

BUNDLE_DIR=""
COSIGN_PUB=""

while [[ $# -gt 0 ]]; do
  case "$1" in
    --bundle-dir) BUNDLE_DIR="$2"; shift 2 ;;
    --cosign-pub) COSIGN_PUB="$2"; shift 2 ;;
    *) usage ;;
  esac
done

[[ -n "${BUNDLE_DIR}" ]] || usage
[[ -f "${BUNDLE_DIR}/SHA256SUMS" ]] || { echo "ERROR: missing ${BUNDLE_DIR}/SHA256SUMS" >&2; exit 1; }

if [[ -n "${COSIGN_PUB}" ]]; then
  command -v cosign >/dev/null 2>&1 || { echo "ERROR: cosign binary required" >&2; exit 1; }
  [[ -f "${BUNDLE_DIR}/SHA256SUMS.sig" ]] || { echo "ERROR: missing ${BUNDLE_DIR}/SHA256SUMS.sig" >&2; exit 1; }
  echo "==> Verifying Cosign signature on SHA256SUMS"
  cosign verify-blob --key "${COSIGN_PUB}" \
    --signature "${BUNDLE_DIR}/SHA256SUMS.sig" \
    "${BUNDLE_DIR}/SHA256SUMS"
fi

echo "==> Verifying SHA-256 checksums of all bundle artifacts"
(
  cd "${BUNDLE_DIR}"
  sha256sum -c SHA256SUMS
)

echo "==> Offline bundle verification PASSED"
