# Administrator setup guide

How to prepare an OpenShift cluster for the EDB CloudNativePG workshop.
Audience: EDB Sales Engineers and Red Hat engineers. Participants do not need this page (see the root `README.md`).

All commands run from the repository root, logged in with `oc` as **cluster-admin**.

## Overview

| Script | Purpose | Status |
| --- | --- | --- |
| `00_check-prereqs.sh` | Read-only check of tools, login, cluster-admin, StorageClass | Recommended |
| `01_install-operator.sh` | EDB CloudNativePG operator (OLM) and image pull secret | **Mandatory** |
| `02_install-minio.sh` | MinIO and the `cnpg` bucket (backup and restore target) | **Mandatory** |
| `03_install-devspaces.sh` | Red Hat OpenShift Dev Spaces | **Mandatory** for the Dev Spaces format; skip if already installed |
| `04_prepare-participants.sh` | Participant users, one project each, RBAC | **Mandatory**, run last |
| `install-cnp-cli.sh` | `oc cnp` plugin on your own machine | Optional |
| `init-workshop.sh` | Generates scenario manifests | **Do not run**: scenarios call it |

Scripts 01, 02 and 03 do not depend on each other and can run independently or in parallel.
The recommended order is 00, 01, 02, 03, 04. Run 04 last, so the projects and roles exist once the operator is in place.
All scripts can be re-run safely.

## 1. Prerequisites

- An OpenShift 4.x cluster, with `oc` logged in as cluster-admin.
- A default StorageClass.
- Internet access (or mirrors) for: the `certified-operators` and `redhat-operators` catalogs, `docker.enterprisedb.com`, `charts.min.io`, and Docker Hub (the MinIO images).
- An EDB subscription token that can pull images from `docker.enterprisedb.com`.
- Local tools: `oc`, `helm` (MinIO), `htpasswd` (participants), `envsubst` (package `gettext`; used by the scenarios).

## 2. Configuration

**`.env`** (repository root, git-ignored) holds the EDB token:

```bash
cp .env.example .env      # then set EDB_SUBSCRIPTION_TOKEN=...
```

You can export `EDB_SUBSCRIPTION_TOKEN` instead. If the pull secret `postgresql-operator-pull-secret` already exists in `openshift-operators`, no token is needed.

**`setup/workshop.env`** sets the naming and size. Each value can be overridden from the environment:

| Variable | Default | Result |
| --- | --- | --- |
| `USER_PREFIX` | `user` | users `user01`, `user02`, ... |
| `PROJECT_PREFIX` | `workshop` | projects `workshop-user01`, ... |
| `PARTICIPANT_COUNT` | `15` | number of participants |

The scenarios read the same file, so the defaults are the safe choice. If you change a prefix, make sure participants run with the same value.

**MinIO credentials.** `02_install-minio.sh` uses `admin` / `password` unless you export `MINIO_ROOT_USER` and `MINIO_ROOT_PASSWORD`. Scenario 01 creates the participants' `minio-creds` secret with `admin` / `password`, so keep the defaults unless you also change that scenario.

## 3. Installation commands (in order)

```bash
./setup/00_check-prereqs.sh admin          # add --crc on OpenShift Local
./setup/01_install-operator.sh             # mandatory
./setup/02_install-minio.sh                # mandatory
./setup/03_install-devspaces.sh            # mandatory for Dev Spaces; skip if installed
./setup/04_prepare-participants.sh         # mandatory; --count N, --prefix NAME, --project-prefix NAME
```

`03_install-devspaces.sh` prints the Dashboard URL at the end: give it to participants.
`04_prepare-participants.sh` prints the user/password/project table (password = user name).

## 4. CRC (OpenShift Local) preparation

CRC is for development, demonstrations and small-scale tests (1 to 3 participants). It cannot run 15 concurrent participants with three PostgreSQL instances each.

```bash
crc setup && crc start
eval "$(crc oc-env)"
oc login -u kubeadmin -p <password> https://api.crc.testing:6443   # see: crc console --credentials
./setup/00_check-prereqs.sh admin --crc
```

Then run 01 to 04 as above, for example `./setup/04_prepare-participants.sh --count 2`.
Dev Spaces is heavy for CRC: you can skip 03 and run the scenarios from your own terminal with `./setup/install-cnp-cli.sh` (below).

## 5. Existing OpenShift cluster preparation

Scripts 01 to 04 contain no CRC-specific logic, but a shared or customer cluster usually needs adaptation:

- **Existing EDB operator.** `01_install-operator.sh` stops with a "conflict" error if the operator is already installed elsewhere or not managed by OLM. It does not reuse it. Reuse the existing operator and skip 01, after checking that the CRD `clusters.postgresql.k8s.enterprisedb.io` exists and the image pull secret works.
- **Existing Dev Spaces.** `03_install-devspaces.sh` keeps existing resources. It refuses a second CheCluster or an incompatible OperatorGroup.
- **Identity provider.** `04_prepare-participants.sh` requires an HTPasswd identity provider that uses the secret `openshift-config/htpass-secret`. If the cluster uses SSO or LDAP, create the HTPasswd provider yourself first (or adapt the script) and agree on this with the cluster owner. Participants get predictable passwords (password = user name): lab use only.
- **Existing S3 storage.** The templates in `scenarios/templates/` point to `http://minio.minio-system.svc.cluster.local:9000` and the bucket `cnpg`. To use another store, adapt the templates.
- **Scenario 05** displays a CRC MinIO console URL (`apps-crc.testing`). On other clusters, use the Route URL printed by `02_install-minio.sh`.
- **Catalogs.** The operator comes from `certified-operators` (channel `fast`) and Dev Spaces from `redhat-operators` (channel `stable`). Disconnected clusters need mirrored catalogs and images.

## 6. Participant provisioning

`04_prepare-participants.sh` adds the users to the HTPasswd secret, creates one project per participant (`workshop-userNN`), grants the namespace-scoped `admin` role, and adds a `workshop-cluster-ops` Role for cluster scale and status. Existing users and passwords are kept. New credentials can take 1 to 2 minutes to become active.

Participants then:

1. Open the Dev Spaces Dashboard URL and log in with `userNN` / `userNN`.
2. Create a workspace from the repository (it contains `devfile.yaml`).
3. Run the scenarios in order: `scenarios/01_deploy_cluster.sh` and so on.

Scenarios 01, 06 and 10 call `setup/init-workshop.sh` themselves to generate the manifests in `scenarios/manifests/`. Do not run it during setup: it needs a participant login.

### Optional: `oc cnp` on your own machine

The provided Dev Spaces workspace image already contains `oc`, `kubectl-cnp` (`oc cnp`), `helm` and `psql`. `install-cnp-cli.sh` is **not needed** there. Use it only when you run the scenarios from your own laptop (typically with CRC):

```bash
./setup/install-cnp-cli.sh        # installs to ~/bin; CNP_CLI_VERSION overrides the version
```

## 7. Basic validation

```bash
oc get csv -n openshift-operators | grep cloud-native-postgresql      # Succeeded
oc get crd clusters.postgresql.k8s.enterprisedb.io
oc -n minio-system get pods                                            # minio Running
oc -n openshift-devspaces get checluster devspaces                     # Active
oc get projects | grep workshop-                                       # one per participant
```

Then check one participant (expect `yes`):

```bash
oc login -u user01 -p user01
oc auth can-i create clusters.postgresql.k8s.enterprisedb.io -n workshop-user01
```

Finally, run `scenarios/01_deploy_cluster.sh` as that participant. `00_check-prereqs.sh` and `04_prepare-participants.sh` also print their own PASS/OK summary.

## 8. Troubleshooting

| Symptom | Check |
| --- | --- |
| `no EDB registry credentials` | Set `EDB_SUBSCRIPTION_TOKEN` (export or `.env`). |
| Operator CSV not `Succeeded`, `ImagePullBackOff` | `oc -n openshift-operators get pods`; verify the token and the pull secret. |
| `package ... not found` or catalog error | `oc get catalogsource -n openshift-marketplace`; the catalog must be enabled and healthy. |
| `conflict: ... already subscribed` / CRD not OLM-managed | An EDB operator already exists: reuse it and skip 01 (section 5). |
| MinIO install fails or hangs | `oc -n minio-system get pods`; check access to `charts.min.io` and Docker Hub, and the default StorageClass. |
| `Bucket cnpg not found` | `oc -n minio-system get pods,jobs`; re-run `02_install-minio.sh`. |
| `no default StorageClass found` | Mark a StorageClass as default. |
| CheCluster not Active | `oc -n openshift-devspaces get pods`; the script prints the phase and pods on timeout. |
| `no HTPasswd identity provider using secret ...` | Configure the HTPasswd provider first (section 5). |
| `htpasswd not found` | macOS: included. Linux: `httpd-tools` or `apache2-utils`. |
| Participant cannot log in right after provisioning | Wait 1 to 2 minutes for the OAuth server to reload. |
| `envsubst not found` | Install `gettext`. |
| `user ... does not match userNN` (scenario start) | The login must match `USER_PREFIX` + two digits (default `userNN`). |

## Current limitations

- No teardown script: remove participant projects, MinIO data and HTPasswd entries manually after the workshop.
- No verification script: use the commands in section 7.
- The operator channel `fast` is not pinned, so the operator version can differ between runs. The PostgreSQL image (17.6) and `kubectl-cnp` (1.30.2) are pinned.
- MinIO endpoint, bucket name and credentials are fixed in the templates and in scenario 01.
- MinIO uses community multi-arch images from Docker Hub.
- `devfile.yaml` references a personal Quay image and GitHub repository: change both when you fork.
