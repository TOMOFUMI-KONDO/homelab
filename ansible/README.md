# Ansible

Ansible playbooks that provision the homelab and Sakura Cloud nodes and initialize their Kubernetes clusters.

## Inventory

Each cluster has an inventory directory under `inventories/`, with per-group vars in its `group_vars/`. `group_vars/all.yml` next to the playbooks applies to every inventory.

- `inventories/homelab/`: the bare-metal nodes in the `control_plane`, `worker` and `dns` groups
- `inventories/sakura/`: the Sakura Cloud nodes in the `control_plane` and `worker` groups. Terraform generates `hosts.yml`, and Git ignores it. See [README.md](../README.md#sakura-cloud-cluster)

## Roles

- `dns`: BIND server on the `dns` host. Its zone template `templates/db.j2` holds a CNAME record for every HTTPRoute hostname. A new HTTPRoute hostname needs an entry there and a bump of the SOA serial
- `k8s_common`: shared node setup that installs containerd, runc and kubeadm/kubelet/kubectl on every k8s node. Component versions are centralized in `roles/k8s_common/defaults/main.yml`
- `k8s_cluster_bootstrap`: `kubeadm init` + Helm + Cilium, run only on `control_plane[0]`
- `k8s_control_plane_join`, `k8s_worker_join`: `kubeadm join`
- `k8s_ceph_setup`: Rook-Ceph disk preparation, run on workers with `storage_device` before `k8s_worker_join`
- `k8s_longhorn_setup`: Longhorn node preparation, run on workers with `longhorn_device` before `k8s_worker_join`. It installs open-iscsi, keeps multipathd off Longhorn volumes and mounts the disk at `/var/lib/longhorn`

## Inventory Vars

The inventories set these vars. Each role skips the part whose var is unset:

| Var | Effect |
| --- | --- |
| `control_plane_endpoint` | DNS name of the API server, passed to `kubeadm init`. Every inventory sets it |
| `private_mac` | MAC address of a private NIC next to the SSH NIC. The node gets its IP by DHCP, uses it as the node IP, and resolves `control_plane_endpoint` to the control plane's private IP |
| `storage_device` | Disk that `k8s_ceph_setup` checks on a worker |
| `longhorn_device` | Disk that `k8s_longhorn_setup` formats and mounts on a worker |
| `ip_unprivileged_port_start` | First privileged port, lowered so that a non-root Envoy in the host network can bind port 443 |

## Playbooks

- `dns.yml`: sets up the BIND server. Run it before `k8s.yml`, which points every node at it
- `k8s.yml`: bootstraps the cluster and joins every node. Its plays run `k8s_common` on every k8s node, then the cluster bootstrap, the control plane join and the worker join in this order

Run one step alone with its tag, `common`, `cluster_bootstrap`, `control_plane_join` or `worker_join`. Only `common` runs `k8s_common`, so pass it together with another tag when the nodes also need the shared setup:

```sh
ansible-playbook -i ansible/inventories/<cluster> ansible/k8s.yml -K --tags worker_join
```

The tags inside the roles, such as `cilium` and `containerd`, narrow a run further to one task group.
