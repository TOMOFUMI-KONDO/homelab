# Ansible

Ansible playbooks that provision bare-metal nodes and initialize the Kubernetes cluster.

## Inventory

`inventory.yml` defines the `control_plane`, `worker` and `dns` groups, with per-group vars in `group_vars/`.

## Roles

- `dns`: BIND server on the `dns` host. Its zone template `templates/db.j2` holds a CNAME record for every HTTPRoute hostname. A new HTTPRoute hostname needs an entry there and a bump of the SOA serial
- `k8s_common`: shared node setup that installs containerd, runc and kubeadm/kubelet/kubectl on every k8s node. Component versions are centralized in `roles/k8s_common/defaults/main.yml`
- `k8s_cluster_bootstrap`: `kubeadm init` + Helm + Cilium, run only on `control_plane[0]`
- `k8s_control_plane_join`, `k8s_worker_join`: `kubeadm join`
- `k8s_ceph_setup`: Rook-Ceph disk preparation, run on workers before `k8s_worker_join`

## Playbooks

- `dns.yml`: sets up the BIND server. Run it before `k8s.yml`, which points every node at it
- `k8s.yml`: bootstraps the cluster and joins every node. Its plays run `k8s_common` on every k8s node, then the cluster bootstrap, the control plane join and the worker join in this order

Run one step alone with its tag, `common`, `cluster_bootstrap`, `control_plane_join` or `worker_join`. Only `common` runs `k8s_common`, so pass it together with another tag when the nodes also need the shared setup:

```sh
ansible-playbook -i ansible/inventory.yml ansible/k8s.yml -K --tags worker_join
```

The tags inside the roles, such as `cilium` and `containerd`, narrow a run further to one task group.

Join a new node by limiting the run to it alone. The join roles delegate the token generation to `control_plane[0]`, so it need not be in the limit:

```sh
ansible-playbook -i ansible/inventory.yml ansible/k8s.yml -K --tags common,worker_join --limit home-k8s-worker02
```
