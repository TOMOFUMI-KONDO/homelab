# Ansible

Ansible playbooks that provision bare-metal nodes and initialize the Kubernetes cluster.

## Inventory

`inventory.yml` defines the `control_plane`, `worker` and `dns` groups, with per-group vars in `group_vars/`.

## Roles

- `k8s/common`: shared node setup that installs containerd, runc, CNI plugins and kubeadm/kubelet/kubectl. Every k8s playbook runs it. Component versions are centralized in `roles/k8s/common/defaults/main.yml`
- `k8s/cluster_bootstrap`: `kubeadm init` + Helm + OVN-Kubernetes, run only on `control_plane[0]`
- `k8s/control_plane_join`, `k8s/worker_join`: `kubeadm join`
- `k8s/ceph_setup`: Rook-Ceph disk preparation, run on workers before `worker_join`
- `dns`: BIND server on the `dns` host. Its zone template `templates/db.j2` holds a CNAME record for every HTTPRoute hostname. A new HTTPRoute hostname needs an entry there and a bump of the SOA serial
- `cert`: CA and server certificate generation, not used

`roles_path` in `ansible.cfg` lists both `./ansible/roles` and `./ansible/roles/k8s`, so playbooks reference every role by its bare name. The paths are relative to the working directory, so `ansible-playbook` must run from the repository root.

## Playbooks

Limit a run to one task group by tag:

```sh
ansible-playbook -i ansible/inventory.yml ansible/playbooks/k8s/cluster_bootstrap.yml --tags ovn_kubernetes
```
