#!/usr/bin/env bash
# -----------------------------------------------------------------------------
# CNPG OpenShift Workshop - Scenario 05
# PostgreSQL Backup
# -----------------------------------------------------------------------------

set -Eeuo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"

source "${REPO_ROOT}/lib/ui.sh"
source "${REPO_ROOT}/lib/logger.sh"
source "${REPO_ROOT}/lib/common.sh"

require_conf workshop.env PROJECT_PREFIX S3_BUCKET S3_ENDPOINT

USER_NAME="$(oc whoami)"
NAMESPACE="${PROJECT_PREFIX}-${USER_NAME}"
CLUSTER_NAME="pg-${USER_NAME}"
BACKUP_NAME="${CLUSTER_NAME}-backup"

show_instruct() {
  ui_note "
# 05 / PostgreSQL Backup

Explore PostgreSQL backup and WAL archiving using
EDB CloudNativePG and S3 object storage.

## What you will learn
- Understand PostgreSQL backup configuration
- Discover WAL archiving
- Trigger an on-demand backup
- Monitor backup execution
- Explore Kubernetes Backup resources
- Verify backup storage in S3

## Prerequisites
- Scenario 01, 02 and 03 completed
- PostgreSQL cluster running
- S3 object storage available

## Expected outcome
A completed PostgreSQL backup stored in S3 object storage,
ready for the restore scenario.
"
  ui_pause
}

play() {

  ui_info "Select your workshop project"
  ui_command "oc project ${NAMESPACE}"
  ui_pause

  ui_info "Explore PostgreSQL backup configuration"
  ui_command "oc get clusters.postgresql.k8s.enterprisedb.io ${CLUSTER_NAME} -o json | jq '.spec.backup'"
  ui_pause

  ui_info "Inspect PostgreSQL backup and WAL archiving status"
  ui_command "oc cnp status ${CLUSTER_NAME}"
  ui_pause

  ui_info "Explore existing PostgreSQL backups"
  ui_command "oc get backups.postgresql.k8s.enterprisedb.io"
  ui_pause

  ui_info "Remove previous workshop backup if present"
  ui_command "oc delete backup.postgresql.k8s.enterprisedb.io ${BACKUP_NAME} --ignore-not-found"
  ui_pause

  ui_info "Trigger an on-demand PostgreSQL backup"
  ui_command "oc cnp backup ${CLUSTER_NAME} --backup-name ${BACKUP_NAME} --method barmanObjectStore"
  ui_pause

  ui_info "Monitor PostgreSQL backup execution"
  ui_watch "oc get backup.postgresql.k8s.enterprisedb.io ${BACKUP_NAME}"
  ui_pause

  ui_info "Inspect PostgreSQL backup details"
  ui_command "oc describe backup.postgresql.k8s.enterprisedb.io ${BACKUP_NAME}"
  ui_pause

  ui_info "Verify PostgreSQL backup completion"
  ui_command "oc get backup.postgresql.k8s.enterprisedb.io ${BACKUP_NAME} -o jsonpath='{.status.phase}{\"\\n\"}'"
  ui_pause

  ui_info "Explore PostgreSQL backup history"
  ui_command "oc get backups.postgresql.k8s.enterprisedb.io -l k8s.enterprisedb.io/cluster=${CLUSTER_NAME}"
  ui_pause

  ui_info "Explore backup storage in S3"
  ui_note "
Endpoint: ${S3_ENDPOINT}

Bucket: ${S3_BUCKET}

Use your instructor's object storage console (or any S3 client) to explore
the backup objects created for your PostgreSQL cluster.

Note: the bucket is shared between workshop participants.
"
  ui_pause

  ui_success "PostgreSQL backup scenario completed."
  ui_info "Next scenario: 06_restore.sh"
}

main() {
  clear
  show_instruct
  play
}

main "$@"