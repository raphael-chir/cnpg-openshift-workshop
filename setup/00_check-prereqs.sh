#!/usr/bin/env bash
# -----------------------------------------------------------------------------
# setup/00_check-prereqs.sh
# Read-only prerequisite checker for the standalone workshop on OpenShift Local (CRC): nothing is installed or modified.
# Checks what the setup scripts need: crc (running), oc, helm, htpasswd, cluster-admin access on the CRC cluster, default StorageClass.
# Usage: ./setup/00_check-prereqs.sh
# -----------------------------------------------------------------------------
set -Eeuo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
# shellcheck source=../lib/logger.sh
source "${REPO_ROOT}/lib/logger.sh"
# shellcheck source=../lib/common.sh
source "${REPO_ROOT}/lib/common.sh"

PASS=0; WARN=0; FAIL=0

usage() {
  cat <<EOF
Usage: $(basename "$0")

Checks the prerequisites of the standalone workshop setup on OpenShift Local (CRC): crc installed and running,
oc (in PATH: run eval "\$(crc oc-env)" otherwise), helm, htpasswd, an oc login on the CRC cluster with cluster-admin
access, and a default StorageClass.

Read-only: nothing is installed or modified.
EOF
}

# One logger level per result: SUCCESS = pass, WARN = warning, ERROR = failure.
pass() { log_success "$*"; PASS=$((PASS + 1)); }
warn() { log_warn "$*"; WARN=$((WARN + 1)); }
fail() { log_error "$*"; FAIL=$((FAIL + 1)); }

summary() {
  log_info "Summary: ${PASS} PASS, ${WARN} WARN, ${FAIL} FAIL"
  [[ "${FAIL}" -eq 0 ]]
}

OC_OK=0      # oc present
AUTH_OK=0    # oc authenticated

check_oc() {
  if have oc; then pass "oc installed"; OC_OK=1
  else fail "oc installed (not found in PATH; run: eval \"\$(crc oc-env)\", then re-run this script)"; fi
}

check_auth() {
  if [[ "${OC_OK}" -ne 1 ]]; then
    fail "OpenShift connection (skipped: oc missing)"; return
  fi
  local user server crc_api=""
  if user="$(oc whoami 2>/dev/null)" && [[ -n "${user}" ]]; then
    pass "OpenShift connection (user: ${user})"; AUTH_OK=1
  else
    fail "OpenShift connection (API unreachable or not logged in: run 'oc login', see 'crc console --credentials')"
    return
  fi
  # The login must target the CRC cluster (API URL as printed by CRC itself), not another cluster.
  server="$(oc whoami --show-server 2>/dev/null || true)"
  have crc && crc_api="$(crc console --credentials 2>/dev/null | grep -Eo 'https://[^ ]+:6443' | head -n1 || true)"
  if [[ -z "${crc_api}" ]]; then warn "CRC cluster (could not read the API URL from 'crc console --credentials'; oc targets ${server})"
  elif [[ "${server}" == "${crc_api}" ]]; then pass "oc targets the CRC cluster (${server})"
  else fail "oc targets ${server}, not the CRC cluster ${crc_api} (run 'oc login', see 'crc console --credentials')"; fi
}

check_default_sc() {
  local out=""
  if [[ "${AUTH_OK}" -ne 1 ]]; then
    fail "Default StorageClass (skipped: not authenticated)"; return
  fi
  out="$(oc get storageclass \
    -o jsonpath='{range .items[?(@.metadata.annotations.storageclass\.kubernetes\.io/is-default-class=="true")]}{.metadata.name}{"\n"}{end}' \
    2>/dev/null || true)"
  out="${out%%$'\n'*}"
  if [[ -n "${out}" ]]; then pass "Default StorageClass: ${out}"
  else fail "Default StorageClass not found (or not readable)"; fi
}

check_crc() {
  local ok=0
  if have crc; then pass "crc installed"; ok=1; else fail "crc installed (not found in PATH)"; fi
  if [[ "${ok}" -ne 1 ]]; then fail "CRC running (skipped: crc missing)"
  elif crc_is_running; then pass "CRC running"
  else fail "CRC running (OpenShift not reported as Running by 'crc status'; start it yourself)"; fi
}

run_checks() {
  check_crc
  check_oc
  if have helm; then pass "helm installed"; else fail "helm installed (not found in PATH)"; fi
  check_auth

  if [[ "${AUTH_OK}" -eq 1 ]]; then
    if [[ "$(oc auth can-i '*' '*' --all-namespaces 2>/dev/null || true)" == "yes" ]]; then
      pass "Cluster-admin privileges"
    else
      fail "Cluster-admin privileges (oc auth can-i '*' '*' --all-namespaces != yes)"
    fi
  else
    fail "Cluster-admin privileges (skipped: not authenticated)"
  fi

  check_default_sc
  if have htpasswd; then pass "htpasswd installed"
  else fail "htpasswd installed (not found in PATH; macOS: included; Linux: httpd-tools or apache2-utils)"; fi
}

main() {
  [[ $# -eq 0 ]] || { usage >&2; exit 2; }
  log_section "EDB CNPG Workshop — Prerequisites (OpenShift Local)"
  run_checks
  summary
}

main "$@"
