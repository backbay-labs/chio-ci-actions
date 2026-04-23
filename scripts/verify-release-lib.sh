#!/usr/bin/env bash
# Shared verification helpers for chio release artifacts.
# Sourced by each repo's scripts/verify-release.sh.
#
# Emits colorised green/red per check and exits non-zero on any failure.
# Intended to be invocable both locally (dev laptop with `slsa-verifier`,
# `cosign`, `gh`) and inside CI.
#
# Placeholders: callers can override CHIO_GH_OWNER/CHIO_RELEASE_REPO for their
# fork. Defaults to `owner/...` so verification against a real release requires
# `export CHIO_GH_OWNER=<your-gh-org>` first.

set -euo pipefail

CHIO_GH_OWNER="${CHIO_GH_OWNER:-owner}"
CHIO_DRY_RUN="${CHIO_DRY_RUN:-false}"

_red()   { printf "\033[31m%s\033[0m\n" "$*"; }
_green() { printf "\033[32m%s\033[0m\n" "$*"; }
_yellow(){ printf "\033[33m%s\033[0m\n" "$*"; }

chio::need() {
  local tool="$1"
  if ! command -v "$tool" >/dev/null 2>&1; then
    _red "  [FAIL] missing required tool: $tool"
    return 1
  fi
  return 0
}

chio::require_tools() {
  local missing=0
  for t in "$@"; do
    chio::need "$t" || missing=$((missing+1))
  done
  if [[ "$missing" -gt 0 ]]; then
    _red "verify-release: $missing required tools missing; see chio-ci-actions/README.md for install instructions."
    exit 2
  fi
}

# chio::download_npm <package> <version> <dest-dir>
# prints the tarball path on stdout.
chio::download_npm() {
  local pkg="$1" ver="$2" dest="$3"
  mkdir -p "$dest"
  (cd "$dest" && npm pack "${pkg}@${ver}" --silent) \
    | tr -d '\r' | tail -1
}

# chio::verify_npm_provenance <package> <version>
chio::verify_npm_provenance() {
  local pkg="$1" ver="$2"
  if ! chio::need npm; then return 1; fi
  if [[ "$CHIO_DRY_RUN" == "true" ]]; then
    _yellow "  [DRY] would: npm audit signatures $pkg@$ver"
    return 0
  fi
  # `npm audit signatures` verifies both registry signatures and attached
  # provenance. Requires npm >=9.5.
  npm audit signatures "${pkg}@${ver}" \
    && _green "  [OK]  npm provenance verified for $pkg@$ver" \
    || { _red "  [FAIL] npm provenance for $pkg@$ver"; return 1; }
}

# chio::verify_slsa_npm <tarball> <package> <source-repo>
chio::verify_slsa_npm() {
  local tarball="$1" pkg="$2" src="$3"
  if [[ "$CHIO_DRY_RUN" == "true" ]]; then
    _yellow "  [DRY] would: slsa-verifier verify-npm-package $tarball (pkg=$pkg src=$src)"
    return 0
  fi
  if ! chio::need slsa-verifier; then return 1; fi
  slsa-verifier verify-npm-package "$tarball" \
    --package-name "$pkg" \
    --source-uri "github.com/$src" \
    && _green "  [OK]  SLSA provenance verified ($tarball)" \
    || { _red "  [FAIL] SLSA provenance ($tarball)"; return 1; }
}

# chio::verify_slsa_blob <artifact> <provenance-file> <source-repo>
chio::verify_slsa_blob() {
  local art="$1" prov="$2" src="$3"
  if [[ "$CHIO_DRY_RUN" == "true" ]]; then
    _yellow "  [DRY] would: slsa-verifier verify-artifact $art (prov=$prov src=$src)"
    return 0
  fi
  if ! chio::need slsa-verifier; then return 1; fi
  slsa-verifier verify-artifact "$art" \
    --provenance-path "$prov" \
    --source-uri "github.com/$src" \
    && _green "  [OK]  SLSA provenance verified ($art)" \
    || { _red "  [FAIL] SLSA provenance ($art)"; return 1; }
}

# chio::verify_cosign_blob <artifact> <sig> <cert> <identity-regex>
chio::verify_cosign_blob() {
  local art="$1" sig="$2" cert="$3" id_regex="$4"
  if [[ "$CHIO_DRY_RUN" == "true" ]]; then
    _yellow "  [DRY] would: cosign verify-blob $art"
    return 0
  fi
  if ! chio::need cosign; then return 1; fi
  cosign verify-blob \
    --signature "$sig" \
    --certificate "$cert" \
    --certificate-identity-regexp "$id_regex" \
    --certificate-oidc-issuer "https://token.actions.githubusercontent.com" \
    "$art" \
    && _green "  [OK]  cosign sig verified ($art)" \
    || { _red "  [FAIL] cosign sig ($art)"; return 1; }
}

# chio::verify_cosign_image <image-ref> <identity-regex>
chio::verify_cosign_image() {
  local img="$1" id_regex="$2"
  if [[ "$CHIO_DRY_RUN" == "true" ]]; then
    _yellow "  [DRY] would: cosign verify $img"
    return 0
  fi
  if ! chio::need cosign; then return 1; fi
  cosign verify \
    --certificate-identity-regexp "$id_regex" \
    --certificate-oidc-issuer "https://token.actions.githubusercontent.com" \
    "$img" >/dev/null \
    && _green "  [OK]  cosign image signature verified ($img)" \
    || { _red "  [FAIL] cosign image ($img)"; return 1; }
}

# chio::verify_sha256 <file> <expected-hex>
chio::verify_sha256() {
  local f="$1" expected="$2"
  local got
  got="$(shasum -a 256 "$f" | awk '{print $1}')"
  if [[ "$got" == "$expected" ]]; then
    _green "  [OK]  sha256 match: $got"
  else
    _red "  [FAIL] sha256 mismatch: got=$got want=$expected"
    return 1
  fi
}

chio::summary() {
  local name="$1" failed="$2"
  if [[ "$failed" -eq 0 ]]; then
    _green "=== $name: ALL CHECKS PASSED ==="
  else
    _red "=== $name: $failed CHECK(S) FAILED ==="
    exit 1
  fi
}
