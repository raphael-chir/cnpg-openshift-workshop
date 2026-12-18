#!/usr/bin/env bash
set -Eeuo pipefail

# Shared helper functions for the workshop scripts.
# Source lib/logger.sh first: these helpers use log_* and die.

have() { command -v "$1" >/dev/null 2>&1; }

# Configuration lives in conf/ at the repository root (resolved from this file, whatever the current directory):
#   conf/.env          administrator only: private, git-ignored (template: conf/.env.example)
#   conf/workshop.env  version-controlled workshop parameters, read by administrators and participants
# Plain KEY=VALUE lines, never executed. Each caller selects the file explicitly and names the variables it needs.
CONF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/conf"

# load_conf FILE VAR...: for each VAR that is not already set (non-empty) in the environment, read it from
# conf/FILE (last line wins, surrounding quotes removed) and export it. Variables not named are never read.
load_conf() {
  local file="${CONF_DIR}/$1" var line
  shift
  [[ -f "${file}" ]] || return 0
  for var in "$@"; do
    [[ -z "${!var:-}" ]] || continue
    line="$(grep "^${var}=" "${file}" | tail -n1 || true)"
    line="${line#"${var}="}"; line="${line%$'\r'}"; line="${line#[\"\']}"; line="${line%[\"\']}"
    [[ -z "${line}" ]] || export "${var}=${line}"
  done
}

# require_conf FILE VAR...: load_conf, then die with the list of variables that are still empty and where to set them.
require_conf() {
  local name="$1" var missing=() where="conf/$1"
  load_conf "$@"
  shift
  for var in "$@"; do
    [[ -n "${!var:-}" ]] || missing+=("${var}")
  done
  [[ "${name}" != ".env" ]] || where="conf/.env, see conf/.env.example"
  [[ ${#missing[@]} -eq 0 ]] || die "missing configuration: ${missing[*]} (set in ${where}, or export it)"
}

# The participant S3 Secret: created by scenario 01, read by the CNPG manifests. Checks use key names only, values are
# never read or printed.
S3_SECRET_NAME="s3-creds"
S3_SECRET_KEYS=(ACCESS_KEY_ID ACCESS_SECRET_KEY REGION)

# s3_secret_problem NAMESPACE: print what is wrong with the Secret and return 1, or print nothing and return 0.
s3_secret_problem() {
  local keys key missing=()
  keys="$(oc -n "$1" get secret "${S3_SECRET_NAME}" \
    -o 'go-template={{range $k, $v := .data}}{{if $v}}{{$k}}{{"\n"}}{{end}}{{end}}' 2>/dev/null)" \
    || { echo "secret ${S3_SECRET_NAME} not found in namespace $1"; return 1; }
  for key in "${S3_SECRET_KEYS[@]}"; do
    grep -qx "${key}" <<<"${keys}" || missing+=("${key}")
  done
  [[ ${#missing[@]} -eq 0 ]] || { echo "secret ${S3_SECRET_NAME} in namespace $1 lacks non-empty key(s): ${missing[*]}"; return 1; }
}

# require_s3_secret NAMESPACE: stop when the Secret is missing or incomplete.
require_s3_secret() {
  local problem
  problem="$(s3_secret_problem "$1")" \
    || die "${problem}. Run scenario 01 first: it creates the Secret"
  log_success "S3 credentials Secret ${S3_SECRET_NAME} present in $1"
}

# wait_until <timeout-seconds> <command...>: poll every 5s, return 1 on timeout.
wait_until() {
  local deadline=$((SECONDS + $1)); shift
  until "$@"; do
    (( SECONDS < deadline )) || return 1
    sleep 5
  done
}

# oc is installed and logged in. Shows which cluster and user the script is about to act on.
require_oc_login() {
  have oc || die "oc not found in PATH"
  oc whoami >/dev/null 2>&1 || die "not authenticated to OpenShift (run 'oc login')"
  log_info "Target cluster: $(oc whoami --show-server 2>/dev/null || echo unknown) (user: $(oc whoami))"
  log_success "OpenShift connection"
}

require_cluster_admin() {
  [[ "$(oc auth can-i '*' '*' --all-namespaces 2>/dev/null || true)" == "yes" ]] \
    || die "cluster-admin privileges required (oc auth can-i '*' '*' --all-namespaces)"
  log_success "Cluster-admin privileges"
}

# check_catalog <package> <catalog-source> <channel>: the OLM package is served by that
# catalog and offers that channel (read-only).
check_catalog() {
  local package="$1" catalog="$2" channel="$3" ns="openshift-marketplace" src channels
  src="$(oc -n "${ns}" get packagemanifest "${package}" -o 'jsonpath={.status.catalogSource}' 2>/dev/null || true)"
  [[ -n "${src}" ]] || die "package ${package} not found in ${ns}: is the ${catalog} catalog enabled and healthy? (oc get catalogsource -n ${ns})"
  [[ "${src}" == "${catalog}" ]] || die "package ${package} is served by catalog '${src}', expected '${catalog}'"
  channels="$(oc -n "${ns}" get packagemanifest "${package}" -o 'jsonpath={.status.channels[*].name}' 2>/dev/null || true)"
  [[ " ${channels} " == *" ${channel} "* ]] || die "channel '${channel}' not available for ${package} (available: ${channels:-none})"
  log_success "OLM catalog available (${catalog}/${package}, channel ${channel})"
}

# Return 0 if CRC reports the OpenShift cluster as Running. Read-only.
crc_is_running() {
  local out
  out="$(crc status -o json 2>/dev/null)" || return 1
  grep -Eq '"openshiftStatus"[[:space:]]*:[[:space:]]*"Running"' <<<"${out}"
}
