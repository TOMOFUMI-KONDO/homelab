# kubernetes-bootstrap

Bootstrap automation for a bare-metal homelab Kubernetes cluster.

- `ansible/`: provisions the nodes and initializes the cluster with kubeadm
- `kustomize/`: manifests for every post-bootstrap component, synced by ArgoCD
- `grafana/dashboards/`: Grafana dashboards, pulled by Grafana Git Sync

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

3. Install ArgoCD and register the Applications

   ```sh
   kubectl apply --server-side -k kustomize/argocd/core
   kubectl apply --server-side -k kustomize/argocd/applications
   ```

4. Create the Secrets listed in [kustomize/README.md](kustomize/README.md)
