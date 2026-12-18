[![Generic badge](https://img.shields.io/badge/Version-1.0.0--rc.1-blue.svg)](https://shields.io/)
[![Maintenance](https://img.shields.io/badge/Maintained%3F-yes-green.svg)](https://GitHub.com/Naereen/StrapDown.js/graphs/commit-activity)
![Maintainer](https://img.shields.io/badge/maintainer-raphael.chir@enterprisedb.com-blue)

# PostgreSQL on OpenShift — Hands-on Workshop

Deploy, operate, protect, and upgrade PostgreSQL on OpenShift using the **EDB CloudNativePG operator**.

This workshop is guided and hands-on. You will work in your own OpenShift namespace, using a terminal in **OpenShift Dev Spaces**. No previous operator experience is required, but basic `oc` and PostgreSQL knowledge helps.

> **Preparing the environment (EDB and Red Hat engineers)?** See the [administrator setup guide](setup/README.md).

<p align="center">
  <img src="docs/image-openshift.png" width="48%" />
  <img src="docs/image-devspace.png" width="48%" />
</p>

## What you will do

| Step | Lab | What you will learn |
| --- | --- | --- |
| 01 | Deploy a cluster | Create a three-instance PostgreSQL cluster with the operator. |
| 02 | Explore the cluster | Inspect Pods, services, storage, and cluster status. |
| 03 | Generate a workload | Connect to PostgreSQL, create data, and run queries. |
| 04 | Administer PostgreSQL | Explore day-to-day configuration and operations. |
| 05 | Back up | Create and inspect a backup stored in S3 object storage. |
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
- A shared S3-compatible object storage service (bucket) for backups. Its provider does not matter to you: the labs are the same.
- Your own namespace and the permissions needed for the labs. You do not need to create or copy any configuration file: scenario 01 sets up your object storage credentials.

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

> The workshop uses your assigned namespace. Do not create or delete namespaces, install operators, or change shared object storage resources.

## How the labs work

Each scenario is a guided shell script. It explains the objective, shows the commands being executed, and pauses so you can inspect the results.

You will use:

- `oc` to inspect OpenShift resources.
- `oc cnp` to interact with PostgreSQL clusters.
- SQL to examine and validate data.
- S3-compatible object storage for backup and recovery.

The restore lab creates a **separate** cluster: the original PostgreSQL cluster remains unchanged.

## Bonus — Run it at home with OpenShift Local (CRC)

You can reproduce the workshop on your own machine with OpenShift Local (`crc`), provided you have an EDB subscription or trial entitlement for the operator and PostgreSQL images.

CRC does not provide the instructor environment (operator, object storage, participant projects). The administrator guide installs it (operator, Garage object storage, optional Dev Spaces, participant projects). Follow the CRC instructions in the [administrator setup guide](setup/README.md), then run the scenarios in the same order as the table above.

> **Note:** CRC is meant for small-scale, self-guided use. Your local environment may need more resources than the classroom setup.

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