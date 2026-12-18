#!/usr/bin/env bash
# -----------------------------------------------------------------------------
# setup/02_install-garage.sh
# Install or reconcile Garage (Helm chart 0.10.8, Garage v2.6.0), the single-node in-cluster S3 store of the
# standalone CRC workshop (backup and restore target).
# Access key, bucket, region: S3_ACCESS_KEY_ID, S3_SECRET_ACCESS_KEY, S3_BUCKET and S3_REGION (conf/workshop.env).
# Prerequisites: oc logged in as cluster-admin, helm, a default StorageClass.
# Usage: ./setup/02_install-garage.sh
# -----------------------------------------------------------------------------
set -Eeuo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
# shellcheck source=../lib/logger.sh
source "${REPO_ROOT}/lib/logger.sh"
# shellcheck source=../lib/common.sh
source "${REPO_ROOT}/lib/common.sh"

CHART_VERSION="0.10.8"
CHART_REPO="https://garagehq.deuxfleurs.fr/_helm"
RELEASE="garage"
GARAGE_NS="garage-system"
POD="${RELEASE}-0"
VALUES="${SCRIPT_DIR}/values-garage.yaml"
ENDPOINT="http://${RELEASE}.${GARAGE_NS}.svc.cluster.local:3900"

usage() {
  cat <<USAGE
Usage: $(basename "$0")

Installs Garage on the cluster oc is currently logged in to (OpenShift Local).

Configuration (conf/workshop.env or exported): S3_ACCESS_KEY_ID, S3_SECRET_ACCESS_KEY, S3_BUCKET, S3_REGION.
Garage only accepts S3 requests signed for S3_REGION: the clients must use the same value.
Garage import rules (Garage v2.6.0, Key::import): the key ID has 8 characters or more among A-Z a-z 0-9 - _ .,
the secret has 16 or more printable ASCII characters. Credentials are never generated: define them in conf/workshop.env.
S3_ENDPOINT in conf/workshop.env must be the internal endpoint printed at the end.
USAGE
}

# The Garage CLI runs inside the pod (the image has no shell, only /garage).
garage_cli() { oc -n "${GARAGE_NS}" exec "${POD}" -c garage -- /garage "$@"; }

preflight() {
  have helm || die "helm not found in PATH"
  require_conf workshop.env S3_ACCESS_KEY_ID S3_SECRET_ACCESS_KEY S3_BUCKET S3_REGION
  # Same rules as Garage's Key::import (ASCII only, whatever the locale).
  local LC_ALL=C
  [[ "${S3_ACCESS_KEY_ID}" =~ ^[A-Za-z0-9._-]{8,}$ ]] \
    || die "S3_ACCESS_KEY_ID is not a valid Garage key ID: 8 characters or more among A-Z a-z 0-9 - _ . (see --help)"
  [[ "${S3_SECRET_ACCESS_KEY}" =~ ^[[:graph:]]{16,}$ ]] \
    || die "S3_SECRET_ACCESS_KEY is not a valid Garage secret key: 16 printable ASCII characters or more (see --help)"
  [[ -f "${VALUES}" ]] || die "values file not found: ${VALUES}"
  require_oc_login
  local sc
  sc="$(oc get storageclass \
    -o jsonpath='{range .items[?(@.metadata.annotations.storageclass\.kubernetes\.io/is-default-class=="true")]}{.metadata.name}{"\n"}{end}' \
    2>/dev/null | head -n1 || true)"
  [[ -n "${sc}" ]] || die "no default StorageClass found"
  log_success "Prerequisites (default StorageClass: ${sc})"
}

ensure_namespace() {
  if oc get namespace "${GARAGE_NS}" >/dev/null 2>&1; then
    log_info "Namespace ${GARAGE_NS} exists"
  else
    oc create namespace "${GARAGE_NS}" >/dev/null || die "could not create namespace ${GARAGE_NS}"
    log_success "Namespace ${GARAGE_NS} created"
  fi
}

install_chart() {
  log_info "Installing Garage chart ${CHART_VERSION}"
  helm upgrade --install "${RELEASE}" garage --repo "${CHART_REPO}" \
    --namespace "${GARAGE_NS}" --version "${CHART_VERSION}" \
    --values "${VALUES}" --set "garage.s3.api.region=${S3_REGION}" --wait --timeout 10m >/dev/null \
    || die "helm upgrade --install failed (see: helm -n ${GARAGE_NS} status ${RELEASE}; oc -n ${GARAGE_NS} get pods,events; network access to garagehq.deuxfleurs.fr?)"
  log_success "Helm release ${RELEASE} deployed"
}

# Single-node mode assigns the layout by itself: no node may be left without a role.
verify_layout() {
  local i out=""
  for (( i = 1; i <= 20; i++ )); do
    out="$(garage_cli status 2>/dev/null || true)"
    if grep -q 'HEALTHY NODES' <<<"${out}" && ! grep -q 'NO ROLE ASSIGNED' <<<"${out}"; then
      log_success "Garage single-node layout applied"; return 0
    fi
    sleep 3
  done
  die "Garage has no cluster layout (oc -n ${GARAGE_NS} logs ${POD}; oc -n ${GARAGE_NS} exec ${POD} -c garage -- /garage status)"
}

# Import the access key if absent. An existing key with another secret is reported, never replaced.
# The CLI only accepts the secret as an argument: it is never printed, and its output is discarded.
ensure_key() {
  local info
  if info="$(garage_cli key info --show-secret "${S3_ACCESS_KEY_ID}" 2>/dev/null)"; then
    [[ "${info}" == *"${S3_SECRET_ACCESS_KEY}"* ]] \
      || die "access key ${S3_ACCESS_KEY_ID} already exists in Garage with a different secret: refusing to replace it (use another key, or fix S3_SECRET_ACCESS_KEY)"
    log_info "Access key ${S3_ACCESS_KEY_ID} exists"
    return 0
  fi
  garage_cli key import --yes -n workshop "${S3_ACCESS_KEY_ID}" "${S3_SECRET_ACCESS_KEY}" >/dev/null 2>&1 \
    || die "could not import access key ${S3_ACCESS_KEY_ID} (oc -n ${GARAGE_NS} exec ${POD} -c garage -- /garage key list)"
  log_success "Access key ${S3_ACCESS_KEY_ID} imported"
}

ensure_bucket() {
  if garage_cli bucket info "${S3_BUCKET}" >/dev/null 2>&1; then
    log_info "Bucket ${S3_BUCKET} exists"
  else
    garage_cli bucket create "${S3_BUCKET}" >/dev/null \
      || die "could not create bucket ${S3_BUCKET} (valid S3 bucket name?)"
    log_success "Bucket ${S3_BUCKET} created"
  fi
  garage_cli bucket allow --read --write --owner "${S3_BUCKET}" --key "${S3_ACCESS_KEY_ID}" >/dev/null \
    || die "could not grant access key ${S3_ACCESS_KEY_ID} on bucket ${S3_BUCKET}"
  log_success "Access key allowed on bucket ${S3_BUCKET}"
}

verify_config() {
  local info
  info="$(garage_cli bucket info "${S3_BUCKET}" 2>/dev/null)" \
    || die "bucket ${S3_BUCKET} not found in Garage"
  [[ "${info}" == *"${S3_ACCESS_KEY_ID}"* ]] \
    || die "access key ${S3_ACCESS_KEY_ID} is not authorized on bucket ${S3_BUCKET}"
  log_success "Bucket ${S3_BUCKET} is accessible with the configured access key"
}

main() {
  [[ $# -eq 0 ]] || { usage >&2; exit 2; }

  preflight
  ensure_namespace
  install_chart
  oc -n "${GARAGE_NS}" rollout status "statefulset/${RELEASE}" --timeout=300s >/dev/null \
    || die "statefulset ${RELEASE} not ready in 5 min (oc -n ${GARAGE_NS} get pods,pvc,events)"
  log_success "StatefulSet ${RELEASE} ready"
  verify_layout
  ensure_key
  ensure_bucket
  verify_config
  log_info "Garage internal endpoint: ${ENDPOINT} (S3_ENDPOINT in conf/workshop.env must match)"
}

main "$@"
