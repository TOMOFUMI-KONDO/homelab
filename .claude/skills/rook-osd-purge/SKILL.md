---
name: rook-osd-purge
description: Diagnose Rook-Ceph OSD issues and purge failed OSDs. Use when an OSD pod is not starting, stuck in CrashLoopBackOff, or a node has been recreated and the old OSD needs to be removed.
allowed-tools: >-
  Bash(kubectl get *),
  Bash(kubectl describe *),
  Bash(kubectl logs *),
  Bash(kubectl exec -n rook-ceph deploy/rook-ceph-tools -- ceph osd tree),
  Bash(kubectl exec -n rook-ceph deploy/rook-ceph-tools -- ceph status)
---

# Rook-Ceph OSD Diagnosis and Purge

## Step 1: Check OSD status

```bash
# OSD tree (shows up/down, in/out, CRUSH hierarchy)
kubectl exec -n rook-ceph deploy/rook-ceph-tools -- ceph osd tree

# OSD pod status
kubectl get pod -n rook-ceph -l app=rook-ceph-osd -o wide
```

## Step 2: Identify the failing OSD

```bash
# Describe the failing pod for events and init container status
kubectl describe pod -n rook-ceph <pod-name>

# Check init container logs (activate container is the most common failure point)
kubectl logs -n rook-ceph <pod-name> -c activate --previous
```

### Common failure patterns

| Symptom | Cause |
|---|---|
| `ceph-volume raw list` returns `{}` | Disk has no OSD data (new/wiped disk, node recreated) |
| `no disk found with OSD ID <N>` | OSD metadata doesn't match the physical disk |
| Init container `activate` in CrashLoopBackOff | Usually one of the above |

## Step 3: Safety check before purge

Before purging, you MUST verify that purging is safe:

```bash
# Check cluster health and PG status
kubectl exec -n rook-ceph deploy/rook-ceph-tools -- ceph status
```

### Purge safety matrix

| OSD state | PG status | Safe to purge? |
|---|---|---|
| `down`/`out` (reweight 0) | all `active+clean` | Yes — data already rebalanced |
| `down`/`out` (reweight 0) | degraded/recovering | Wait — rebalancing in progress |
| `up`/`in` | any | NO — ask user for confirmation, data loss risk |

### Rules

- If the target OSD is `up`/`in`, STOP and warn the user about data loss risk. Do NOT proceed without explicit confirmation.
- If PGs are not all `active+clean`, STOP and warn the user that rebalancing is incomplete. Wait or ask the user before proceeding.
- If `min_size` would be violated after purge (i.e., remaining OSD count < pool replica `min_size`), STOP and warn the user.

## Step 4: Purge the OSD

Only proceed if the safety check in Step 3 passes.

```bash
# 1. Purge OSD from Ceph cluster (removes from CRUSH map, auth, etc.)
kubectl exec -n rook-ceph deploy/rook-ceph-tools -- ceph osd purge <osd-id> --yes-i-really-mean-it

# 2. Delete the old OSD deployment
kubectl delete deploy -n rook-ceph rook-ceph-osd-<osd-id>

# 3. Delete the completed osd-prepare job to allow re-creation
kubectl delete job -n rook-ceph rook-ceph-osd-prepare-<node-name>

# 4. Restart the operator to trigger disk rescan
kubectl rollout restart deploy -n rook-ceph rook-ceph-operator
```

## Step 5: Verify recovery

```bash
# Wait ~30s for operator to reconcile, then check:

# New prepare job should appear and complete
kubectl get job -n rook-ceph -l app=rook-ceph-osd-prepare

# New OSD pod should be running
kubectl get pod -n rook-ceph -l app=rook-ceph-osd -o wide

# OSD tree should show the new OSD as up/in
kubectl exec -n rook-ceph deploy/rook-ceph-tools -- ceph osd tree

# Cluster health
kubectl exec -n rook-ceph deploy/rook-ceph-tools -- ceph status
```

## Notes

- Purged OSD IDs are not reused. Rook assigns the next available ID.
- If the node itself is unreachable (ping fails, kubelet stopped), resolve the infrastructure issue first before purging.
- After purge, Ceph will rebalance data across remaining OSDs. Monitor with `ceph -w`.
