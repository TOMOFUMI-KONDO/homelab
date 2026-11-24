# homelab

Bootstrap automation for a bare-metal homelab Kubernetes cluster.

- `ansible/`: provisions the nodes and initializes the cluster with kubeadm. See [ansible/README.md](ansible/README.md)
- `kustomize/`: manifests for every post-bootstrap component, synced by ArgoCD. See [kustomize/README.md](kustomize/README.md)
- `grafana/dashboards/`: Grafana dashboards, pulled by Grafana Git Sync. See [kustomize/grafana/README.md](kustomize/grafana/README.md#dashboards)

## Tech Stack

- CNI: OVN-Kubernetes, with kube-proxy skipped
- Container Runtime: containerd + runc
- Storage: Rook-Ceph
- Observability: Victoria Metrics + Grafana
- Gateway: Envoy Gateway (Gateway API)

## Usage

Run every command from the repository root.

1. Install Ansible and its collections

   ```sh
   pip install -r ansible/requirements.txt
   ansible-galaxy collection install -r ansible/requirements.yml
   ```

2. Bootstrap the cluster and join the nodes

   ```sh
   ansible-playbook -i ansible/inventory.yml ansible/playbooks/k8s/cluster_bootstrap.yml
   ansible-playbook -i ansible/inventory.yml ansible/playbooks/k8s/control_plane_join.yml
   ansible-playbook -i ansible/inventory.yml ansible/playbooks/k8s/worker_join.yml
   ```

3. Install ArgoCD and register the Applications. Ansible does not install ArgoCD, so this first apply is manual

   ```sh
   kubectl apply --server-side -k kustomize/argocd/core
   kubectl apply --server-side -k kustomize/argocd/applications
   ```

4. Create the Secrets listed in [kustomize/README.md](kustomize/README.md#secrets)

## Development

```sh
# Lint
ansible-lint
kube-linter lint kustomize

# Render one kustomization to check its output
kubectl kustomize kustomize/<component>/<dir>
```

CI runs only kube-linter, on PRs that touch `kustomize/**/*.yaml`. `.kube-linter.yaml` skips every `core/` directory because it holds upstream manifests.
