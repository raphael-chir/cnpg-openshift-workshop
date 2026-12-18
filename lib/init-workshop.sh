#!/usr/bin/env bash
# -----------------------------------------------------------------------------
# lib/init-workshop.sh
# Generate all participant manifests from scenarios/templates/*.yaml.tpl into scenarios/manifests/.
# Manifests are always regenerated (deterministic, gitignored). Reads conf/workshop.env only (never conf/.env).
# The workshop namespace is <PROJECT_PREFIX>-<oc whoami>; the current OpenShift project is neither used nor changed.
# -----------------------------------------------------------------------------
set -Eeuo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"

source "${REPO_ROOT}/lib/logger.sh"
source "${REPO_ROOT}/lib/common.sh"

require_conf workshop.env PROJECT_PREFIX S3_BUCKET S3_ENDPOINT

TEMPLATE_DIR="${REPO_ROOT}/scenarios/templates"
OUTPUT_DIR="${REPO_ROOT}/scenarios/manifests"

resolve_target() {
  USER_NAME="$(oc whoami 2>/dev/null)" || die "cannot read current user (run 'oc login' first)"

  NAMESPACE="${PROJECT_PREFIX}-${USER_NAME}"
  export USER_NAME NAMESPACE

  oc get project "${NAMESPACE}" >/dev/null 2>&1 \
    || die "project ${NAMESPACE} not found or not accessible"

  [[ "$(oc auth can-i create clusters.postgresql.k8s.enterprisedb.io -n "${NAMESPACE}" 2>/dev/null || true)" == "yes" ]] \
    || die "${USER_NAME} cannot create EDB PostgreSQL Cluster resources"
}

generate_manifests() {
  local template output name tmp
  local generated=0

  mkdir -p "${OUTPUT_DIR}" || die "cannot create ${OUTPUT_DIR}"

  for template in "${TEMPLATE_DIR}"/*.yaml.tpl; do
    [[ -f "${template}" ]] || continue

    name="$(basename "${template}" .yaml.tpl)"
    output="${OUTPUT_DIR}/${name}.yaml"

    tmp="$(mktemp "${OUTPUT_DIR}/.${name}.XXXXXX")" \
      || die "cannot create temporary manifest"

    envsubst '${USER_NAME} ${NAMESPACE} ${S3_BUCKET} ${S3_ENDPOINT}' < "${template}" > "${tmp}" \
      || { rm -f "${tmp}"; die "failed to generate ${output}"; }

    [[ -s "${tmp}" ]] \
      || { rm -f "${tmp}"; die "generated manifest is empty: ${output}"; }

    mv "${tmp}" "${output}" \
      || { rm -f "${tmp}"; die "cannot write ${output}"; }

    log_success "Generated: ${output}"
    generated=$((generated + 1))
  done

  [[ ${generated} -gt 0 ]] \
    || die "no *.yaml.tpl templates found in ${TEMPLATE_DIR}"

  log_success "Manifests: ${generated} generated"
}

main() {
  [[ $# -eq 0 ]] || { echo "Usage: $(basename "$0")" >&2; exit 2; }

  have oc || die "oc not found in PATH"
  have envsubst || die "envsubst not found (package gettext)"

  [[ -d "${TEMPLATE_DIR}" ]] \
    || die "template directory not found: ${TEMPLATE_DIR}"

  resolve_target
  generate_manifests
}

main "$@"
