# PostgreSQL on OpenShift — Hands-on Workshop

Deploy, operate, protect, and upgrade PostgreSQL on OpenShift using the **EDB CloudNativePG operator**.

This workshop is guided and hands-on. You will work in your own OpenShift namespace, using a terminal in **OpenShift Dev Spaces**. No previous operator experience is required, but basic `oc` and PostgreSQL knowledge helps.

## What you will do

| Step | Lab | What you will learn |
| --- | --- | --- |
| 01 | Deploy a cluster | Create a three-instance PostgreSQL cluster with the operator. |
| 02 | Explore the cluster | Inspect Pods, services, storage, and cluster status. |
| 03 | Generate a workload | Connect to PostgreSQL, create data, and run queries. |
| 04 | Administer PostgreSQL | Explore day-to-day configuration and operations. |
| 05 | Back up | Create and inspect a backup stored in MinIO. |
| 06 | Restore | Recover the backup into a separate PostgreSQL cluster. |
| 07 | High availability | Observe replication and availability behavior. |
| 08 | Failover | Simulate a failure and inspect recovery. |
| 09 | Upgrade PostgreSQL | Explore minor and major version upgrades. |
| 10 | Football Cup simulation | Apply the concepts in a final hands-on scenario. |

**Outcome:** You will understand how an operator manages the PostgreSQL lifecycle on OpenShift, from deployment through recovery and upgrades.

## Join the workshop

Your instructor provides an OpenShift environment with:

- OpenShift Dev Spaces and access to your workspace.
- The EDB PostgreSQL operator already installed.
- A shared MinIO service for backups.
- Your own namespace and the permissions needed for the labs.

**Getting started**

1. Open the Dev Spaces URL provided by your instructor.
2. Start your workspace and open its terminal.
3. Check your identity and namespace:

   ```bash
   oc whoami
   oc project
   ```

4. From the workshop repository, review the available labs:

   ```bash
   ls scenarios/*.sh
   ```

5. Follow the instructor's instructions to run the scenarios **in order**.

> The workshop uses your assigned namespace. Do not create or delete namespaces, install operators, or change shared MinIO resources.

## How the labs work

Each scenario is a guided shell script. It explains the objective, shows the commands being executed, and pauses so you can inspect the results.

You will use:

- `oc` to inspect OpenShift resources.
- `oc cnp` to interact with PostgreSQL clusters.
- SQL to examine and validate data.
- MinIO as S3-compatible storage for backup and recovery.

The restore lab creates a **separate** cluster: the original PostgreSQL cluster remains unchanged.

## Bonus — Run it at home with OpenShift Local (CRC)

You can reproduce the workshop on your own machine, provided you have access to the required EDB images and operator.

**Prerequisites**

- A computer capable of running OpenShift Local, with sufficient CPU, RAM, and disk space.
- OpenShift Local (`crc`) and the `oc` CLI.
- An EDB subscription or trial entitlement for the operator and PostgreSQL images.
- A compatible S3 endpoint such as MinIO for backup/restore.

**1. Start OpenShift Local**

Install a compatible OpenShift Local release following the [official documentation](https://developers.redhat.com/products/openshift-local/overview), then start your cluster:

```bash
crc setup
crc start

eval "$(crc oc-env)"
crc console --credentials
```

> Use the API URL and credentials displayed by `crc console --credentials` to log in with `oc login`. `crc` versions and supported OpenShift releases vary.

**2. Prepare the workshop services**

The instructor-provided environment is **not** created automatically by CRC. Before running the labs, you must provision:

1. The EDB operator and image pull credentials.
2. MinIO (or another S3-compatible object store) and the `cnpg` bucket.
3. A namespace for the labs and the `minio-creds` Secret.
4. The workshop repository and any required CLI extensions, including `oc cnp`.

The workshop manifests expect the MinIO endpoint:

```text
http://minio.minio-system.svc.cluster.local:9000
```

If your local service has a different name or namespace, adjust the manifests accordingly. Use unique object-store paths when repeating the labs.

**3. Run the labs**

Clone the workshop repository, adapt the namespace and configuration to your local environment, and run the scenarios in the same order as the table above.

> **Important:** The local CRC setup is an optional self-guided exercise, not a one-command installation. Operator installation, MinIO provisioning, and Dev Spaces setup are separate prerequisites. Your local environment may need more resources than the classroom setup.

## Useful commands

```bash
oc project
oc get clusters
oc get pods,pvc
oc get backups
oc cnp status <cluster-name>
```

## Cleanup

Follow the cleanup prompts in each scenario. Remove only resources in **your** namespace. Do not delete shared workshop infrastructure or other participants' backup data.

---

**Workshop focus:** PostgreSQL operations on OpenShift — not OpenShift cluster administration.