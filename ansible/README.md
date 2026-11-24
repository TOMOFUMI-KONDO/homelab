# Ansible

Ansible playbooks that provision bare-metal nodes and initialize the Kubernetes cluster.

## Inventory

`inventory.yml` defines the `control_plane`, `worker` and `dns` groups, with per-group vars in `group_vars/`.

## Roles

- `k8s_common`: shared node setup that installs containerd, runc, CNI plugins and kubeadm/kubelet/kubectl on every k8s node. Component versions are centralized in `roles/k8s_common/defaults/main.yml`
- `k8s_cluster_bootstrap`: `kubeadm init` + Helm + OVN-Kubernetes, run only on `control_plane[0]`
- `k8s_control_plane_join`, `k8s_worker_join`: `kubeadm join`
- `k8s_ceph_setup`: Rook-Ceph disk preparation, run on workers before `k8s_worker_join`
- `dns`: BIND server on the `dns` host. Its zone template `templates/db.j2` holds a CNAME record for every HTTPRoute hostname. A new HTTPRoute hostname needs an entry there and a bump of the SOA serial

Playbooks sit directly under `ansible/` next to `roles/`, so Ansible finds every role without `roles_path`. Run `ansible-playbook` from the repository root so that it picks up `ansible.cfg`.

## Playbooks

- `k8s.yml`: bootstraps the cluster and joins every node. Its plays run `k8s_common` on every k8s node, then the cluster bootstrap, the control plane join and the worker join in this order
- `dns.yml`: sets up the BIND server

Run one step alone with its tag, `cluster_bootstrap`, `control_plane_join` or `worker_join`. Each of these tags also runs `k8s_common` on every k8s node:

```sh
ansible-playbook -i ansible/inventory.yml ansible/k8s.yml --tags worker_join
```

The tags inside the roles, such as `ovn_kubernetes` and `containerd`, narrow a run further to one task group.
