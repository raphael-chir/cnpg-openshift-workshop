#!/usr/bin/env bash
# -----------------------------------------------------------------------------
# CNPG OpenShift Workshop - Scenario 06
# PostgreSQL Backup Restore
# -----------------------------------------------------------------------------
set -Eeuo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"

source "${REPO_ROOT}/lib/ui.sh"
source "${REPO_ROOT}/lib/logger.sh"
source "${REPO_ROOT}/lib/common.sh"

require_conf workshop.env PROJECT_PREFIX

USER_NAME="$(oc whoami)"
NAMESPACE="${PROJECT_PREFIX}-${USER_NAME}"
CLUSTER_NAME="pg-${USER_NAME}"
RESTORE_CLUSTER="${CLUSTER_NAME}-restore"
RESTORE_MANIFEST="${REPO_ROOT}/scenarios/manifests/cluster-restore.yaml"

# Initialize participant manifests
# "${REPO_ROOT}/lib/init-workshop.sh"

# The S3 credentials Secret is created by scenario 01
require_s3_secret "${NAMESPACE}"

show_instruct() {
  ui_note "
# 06 / PostgreSQL Backup Restore

Restore PostgreSQL from S3 object storage using native Barman Object Store.

## Objectives
- Verify the available backups
- Restore into a new PostgreSQL cluster (1 instance)
- Observe PostgreSQL recovery
- Verify restored data and cluster health

## Expected outcome
A new PostgreSQL cluster is running with restored data.

## Important
- The source cluster remains unchanged.
- The backup must have been created (same PostgreSQL major version).
- Recovery uses native Barman, not the plugin.
"
  ui_pause
}

play() {
  ui_info "Select your workshop project"
  ui_command "oc project ${NAMESPACE}"
  ui_pause
  
  ui_info "Verify available backups"
  ui_command "oc get backups.postgresql.k8s.enterprisedb.io -o wide"
  ui_pause

  ui_info "Verify S3 credentials"
  ui_command "oc get secret s3-creds"
  ui_pause

  ui_info "Review recovery manifest"
  ui_command "cat ${RESTORE_MANIFEST}"
  ui_pause

  ui_info "Force WAL switch to trigger archiving"
  ui_command "oc cnp psql ${CLUSTER_NAME} -- postgres -c 'SELECT pg_switch_wal();'"
  sleep 5
  ui_info "Monitor WAL archiving"
  ui_watch "oc cnp psql ${CLUSTER_NAME} -- postgres -c 'SELECT last_archived_wal, last_archived_time, failed_count FROM pg_stat_archiver;'"
  ui_pause

  ui_confirm "Restore PostgreSQL into ${RESTORE_CLUSTER}?" || return 0

  ui_info "Create PostgreSQL recovery cluster"
  ui_command "oc apply -f ${RESTORE_MANIFEST}"
  ui_pause

  ui_info "Monitor PostgreSQL cluster initialization"
  ui_watch "oc cnp status ${RESTORE_CLUSTER}"
  ui_pause

  ui_info "Verify recovery cluster resource"
  ui_command "oc get clusters.postgresql.k8s.enterprisedb.io ${RESTORE_CLUSTER}"
  ui_pause

  ui_info "Observe recovery objects"
  ui_command "oc get pods,jobs,pvc -l k8s.enterprisedb.io/cluster=${RESTORE_CLUSTER}"
  ui_pause

  ui_info "Wait for PostgreSQL recovery completion"
  ui_command "oc wait cluster/${RESTORE_CLUSTER} --for=condition=Ready --timeout=300s"
  ui_pause

  ui_info "Verify PostgreSQL version"
  ui_command "oc cnp psql ${RESTORE_CLUSTER} -- app -c \"SHOW server_version;\""
  ui_pause

  ui_info "Verify restored cluster status"
  ui_command "oc cnp status ${RESTORE_CLUSTER}"
  ui_pause

  ui_info "Verify PostgreSQL objects"
  ui_command "oc cnp psql ${RESTORE_CLUSTER} -- app -c \"\\dt\""
  ui_pause

  ui_info "Cleanup restored PostgreSQL cluster"
  if ui_confirm "Delete restored cluster ${RESTORE_CLUSTER} ?"; then
    ui_command "oc delete cluster ${RESTORE_CLUSTER} --ignore-not-found"
    ui_pause
  fi

  ui_success "PostgreSQL restore scenario completed."
  ui_info "Next scenario: 07_high_availability.sh"
}

main() {
  clear
  show_instruct
  play
}

main "$@"