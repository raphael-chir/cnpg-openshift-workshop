# Administrator setup guide

How to prepare a standalone OpenShift Local (CRC) cluster for the EDB CloudNativePG workshop.
Audience: the workshop administrator. Participants do not need this page (see the root `README.md`).

All commands run from the repository root, logged in with `oc` as **cluster-admin**.

## 1. Installation sequence

```bash
crc setup && crc start
eval "$(crc oc-env)"                                   # puts oc in PATH (needed in every new shell)
oc login -u kubeadmin -p <password> https://api.crc.testing:6443   # see: crc console --credentials

./setup/00_check-prereqs.sh
./setup/01_install-operator.sh
./setup/02_install-garage.sh
./setup/03_install-devspaces.sh                        # optional
./setup/04_prepare-participants.sh --count N
```

| Script | Purpose | Status |
| --- | --- | --- |
| `00_check-prereqs.sh` | Read-only check: `crc` running, `oc` in PATH and logged in to the CRC cluster, cluster-admin, `helm`, `htpasswd`, default StorageClass | Recommended |
| `01_install-operator.sh` | EDB CloudNativePG operator (OLM) and image pull secret | **Mandatory** |
| `02_install-garage.sh` | Garage S3 store with the `S3_BUCKET` bucket and the workshop access key (backup and restore target) | **Mandatory** |
| `03_install-devspaces.sh` | Red Hat OpenShift Dev Spaces | Optional (see below) |
| `04_prepare-participants.sh` | Participant users, one project each, RBAC | **Mandatory**, run last |
| `install-cnp-cli.sh` | `oc cnp` plugin on your own machine | Optional |

All scripts can be re-run: they reconcile existing resources and never delete data. CRC is meant for demonstrations and small groups (1 to 3 participants).

**Dev Spaces is optional.** Participants run the scenarios either from Dev Spaces (browser terminal, workspace image in `setup/devspaces-image/` with every tool included) or from a local terminal. Dev Spaces is heavy for CRC: skip `03` if participants use a local terminal. `03_install-devspaces.sh` prints the Dashboard URL at the end; give it to participants. A local terminal needs `oc`, `envsubst` (package `gettext`), `jq` and the `oc cnp` plugin (`./setup/install-cnp-cli.sh`, installs into `~/bin`; `CNP_CLI_VERSION` overrides the version).

## 2. Configuration

Configuration lives in `conf/`. Each variable is defined in exactly one file, and scripts read only the variables they name. Files are plain `KEY=VALUE` lines (nothing is executed). A variable already exported in the shell wins over the file. Scripts never modify these files.

| File | Audience | Git | Variables |
| --- | --- | --- | --- |
| `conf/.env` | **Administrator only** | private, git-ignored | `EDB_SUBSCRIPTION_TOKEN` |
| `conf/workshop.env` | Administrator **and participants** | tracked, no real secrets | `USER_PREFIX`, `PROJECT_PREFIX`, `S3_BUCKET`, `S3_ENDPOINT`, `S3_REGION`, `S3_ACCESS_KEY_ID`, `S3_SECRET_ACCESS_KEY` |

```bash
cp conf/.env.example conf/.env      # then set EDB_SUBSCRIPTION_TOKEN
```

| Variable | Used by | Meaning |
| --- | --- | --- |
| `EDB_SUBSCRIPTION_TOKEN` | `01` | Token to pull images from `docker.enterprisedb.com`. Not needed if the pull secret `postgresql-operator-pull-secret` already exists in `openshift-operators`. |
| `USER_PREFIX`, `PROJECT_PREFIX` | `04`, scenarios | Users are `<USER_PREFIX>01`, ...; projects are `<PROJECT_PREFIX>-<user>`. |
| `S3_BUCKET` | `02`, scenarios | Bucket for backups and WAL archives (each cluster uses its own path). |
| `S3_ENDPOINT` | scenarios | S3 endpoint URL. For the Garage installed by `02` it is `http://garage.garage-system.svc.cluster.local:3900` (printed by `02`). |
| `S3_REGION` | `02`, scenario 01 | Region used to sign S3 requests. Required, no default. Garage only accepts requests signed for this region. |
| `S3_ACCESS_KEY_ID`, `S3_SECRET_ACCESS_KEY` | `02`, scenario 01 | S3 credentials: imported as the Garage access key, then stored by scenario 01 in the participant Secret. |

The S3 credentials in `conf/workshop.env` are generic demonstration values for this isolated, throwaway workshop. **Never commit real credentials**; to use real ones, export the variables in the shell instead of editing the tracked file. They are never generated.

Garage rules, checked by `02` before installing: key ID of 8 characters or more among `A-Z a-z 0-9 - _ .`; secret of 16 printable ASCII characters or more. Garage runs as a single node (no redundancy, 10 Gi data volume, no console). `02` never deletes buckets, keys or volumes, and stops if the access key already exists with a different secret. The Garage chart also creates a ClusterRole allowing its service account to create CRDs (used for Kubernetes node discovery, unnecessary for one node).

## 3. Object storage and participants

Garage is the only object storage installed by this setup. The scenarios and the PostgreSQL manifests use generic S3 settings (`S3_ENDPOINT`, `S3_BUCKET`, `S3_REGION`, credentials), so they work with any S3-compatible store: to use another one, skip `02`, set those variables, and make sure the bucket exists and the key can read, write, list and delete in it.

Participants need no administrator file and no pre-created Secret. They clone the repository (which contains `conf/workshop.env`) and run the scenarios in order. `04_prepare-participants.sh` does not depend on the object storage.

**Scenario 01** creates or updates, in the participant's project `<PROJECT_PREFIX>-<user>`, the Secret `s3-creds` before deploying the cluster. It never prints the values:

| Key | Value |
| --- | --- |
| `ACCESS_KEY_ID` | `S3_ACCESS_KEY_ID` |
| `ACCESS_SECRET_KEY` | `S3_SECRET_ACCESS_KEY` |
| `REGION` | `S3_REGION` |

The manifests reference this Secret for backups, WAL archiving and recovery. Scenario 06 checks that it exists with the three keys (names only).

### Changing `S3_REGION`

1. Edit `S3_REGION` in `conf/workshop.env` and re-run `./setup/02_install-garage.sh`: the chart configuration changes and the Garage pod is rolled by Helm.
2. Participants re-run scenario 01 to update `s3-creds` (`REGION`).
3. Clusters already running keep the old Secret content in their configuration until they pick it up. Whether the PostgreSQL pods must be restarted, or the cluster recreated, is **not confirmed yet** and has to be validated on a real cluster. If backups or WAL archiving fail with a signature or region error after a change, restart the pods or recreate the cluster.

## 4. Participant provisioning

`04_prepare-participants.sh --count N` adds the users to the HTPasswd secret `openshift-config/htpass-secret` (the CRC default identity provider), creates one project per participant (for example `edb-user01`), grants the namespace-scoped `admin` role and adds a `workshop-cluster-ops` Role for cluster scale and status. Existing users and passwords are kept. Passwords equal the user names (lab use only). New credentials can take 1 to 2 minutes to become active.

Participants then log in as `userNN` / `userNN` (Dev Spaces Dashboard, or `oc login` from a local terminal) and run `scenarios/01_deploy_cluster.sh` and the following ones. Scenarios 01 and 10 call `lib/init-workshop.sh` themselves: do not run it during setup. `EDB_SUBSCRIPTION_TOKEN` and `conf/.env` must never reach participants.

## 5. Basic validation

```bash
oc get csv -n openshift-operators | grep cloud-native-postgresql      # Succeeded
oc get crd clusters.postgresql.k8s.enterprisedb.io
oc -n garage-system get pods                                           # garage-0 Running
oc -n openshift-devspaces get checluster devspaces                     # Active (if installed)
oc get projects | grep edb-                                            # one per participant
```

Then, as a participant (expect `yes`): `oc login -u user01 -p user01` and `oc auth can-i create clusters.postgresql.k8s.enterprisedb.io -n edb-user01`. Finally run `scenarios/01_deploy_cluster.sh`.

## 6. Troubleshooting

| Symptom | Check |
| --- | --- |
| `oc installed` fails | Run `eval "$(crc oc-env)"` in the current shell, then re-run the script. |
| `oc targets ..., not the CRC cluster` | `oc login` to the CRC cluster (`crc console --credentials`). |
| `no EDB registry credentials` | Set `EDB_SUBSCRIPTION_TOKEN` (export or `conf/.env`). |
| Operator CSV not `Succeeded`, `ImagePullBackOff` | `oc -n openshift-operators get pods`; verify the token and the pull secret. |
| `package ... not found` or catalog error | `oc get catalogsource -n openshift-marketplace`; the catalog must be enabled and healthy. |
| `conflict: ... already subscribed` / CRD not OLM-managed | An EDB operator already exists: remove it or reuse it and skip `01`. |
| Garage pod does not start | `oc -n garage-system get pods,pvc,events`; check the default StorageClass and access to Docker Hub. |
| `not a valid Garage key ID` / `secret key` | See the Garage rules in section 2. |
| `already exists in Garage with a different secret` | Use another key ID, or fix `S3_SECRET_ACCESS_KEY`. |
| `no default StorageClass found` | Mark a StorageClass as default. |
| CheCluster not Active | `oc -n openshift-devspaces get pods`; the script prints the phase and pods on timeout. |
| `no HTPasswd identity provider using secret ...` | The cluster OAuth must have an HTPasswd provider using `openshift-config/htpass-secret` (CRC default). |
| `htpasswd not found` | macOS: included. Linux: `httpd-tools` or `apache2-utils`. |
| Participant cannot log in right after provisioning | Wait 1 to 2 minutes for the OAuth server to reload. |
| `envsubst not found` (scenario start) | Install `gettext` on the participant machine. |
| `missing configuration: ...` | Set the listed variables in the named file (`conf/.env` for the token, see `conf/.env.example`), or export them. |
| `secret s3-creds not found` / `lacks non-empty key(s)` (scenario 06) | Run scenario 01 first: it creates the Secret. |

## 7. Limitations

- No teardown script: remove participant projects, Garage data and HTPasswd entries manually after the workshop.
- The operator channel `fast` is not pinned, so the operator version can differ between runs. The PostgreSQL image (17.6) and `kubectl-cnp` (1.30.2) are pinned.
- The S3 credentials are demonstration values in a tracked file, stored in a plain Secret in each participant project and shared by all participants. The Garage secret and the Secret values also appear in command-line arguments (`oc exec ... key import`, `oc create secret`) while the commands run: acceptable on an isolated lab only.
- `devfile.yaml` references a personal Quay image and GitHub repository: change both when you fork.
