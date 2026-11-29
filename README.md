# homelab

Bootstrap automation for a homelab Kubernetes platform with two deploy targets: a bare-metal cluster at home and an AWS EKS cluster.

- `ansible/`: provisions the homelab nodes and initializes the cluster with kubeadm. See [ansible/README.md](ansible/README.md)
- `terraform/eks/`: creates the EKS cluster. See [terraform/README.md](terraform/README.md)
- `kustomize/`: manifests for every post-bootstrap component, synced by ArgoCD. See [kustomize/README.md](kustomize/README.md)
- `grafana/dashboards/`: Grafana dashboards, pulled by Grafana Git Sync. See [kustomize/base/grafana/README.md](kustomize/base/grafana/README.md#dashboards)

## Tech Stack

| Layer | homelab | eks |
| --- | --- | --- |
| Provisioning | Ansible + kubeadm | Terraform, EKS Auto Mode |
| CNI | OVN-Kubernetes, with kube-proxy skipped | Amazon VPC CNI |
| Container Runtime | containerd + runc | containerd, managed by EKS |
| Storage | Rook-Ceph | Amazon EBS gp3 |
| Load Balancer | MetalLB | Network Load Balancer |
| Observability | Victoria Metrics + Grafana | Victoria Metrics + Grafana |
| Gateway | Envoy Gateway (Gateway API) | Envoy Gateway (Gateway API) |

## Usage

Run every command from the repository root.

### Homelab Cluster

1. Install Ansible and its collections

   ```sh
   pip install -r ansible/requirements.txt
   ansible-galaxy collection install -r ansible/requirements.yml
   ```

2. Bootstrap the cluster and join the nodes

   ```sh
   ansible-playbook -i ansible/inventory.yml ansible/k8s.yml
   ```

3. Install ArgoCD and register the Applications. Ansible does not install ArgoCD, so this first apply is manual

   ```sh
   kubectl apply --server-side -k kustomize/base/argocd/core
   kubectl apply --server-side -k kustomize/overlays/homelab/argocd/applications
   ```

4. Create the Secrets listed in [kustomize/README.md](kustomize/README.md#secrets)

### EKS Cluster

1. Create the cluster and write its credentials to `~/.kube/config`. See [terraform/README.md](terraform/README.md#create-the-cluster)

2. Install ArgoCD and register the Applications

   ```sh
   kubectl apply --server-side -k kustomize/base/argocd/core
   kubectl apply --server-side -k kustomize/overlays/eks/argocd/applications
   ```

3. Create the Secrets listed in [kustomize/README.md](kustomize/README.md#secrets)

4. Allow only the home network to reach the NLB. No route has authentication, and the NLB accepts `0.0.0.0/0` until this patch. The IP stays out of Git, so patch it by hand, and again whenever the home IP changes

   ```sh
   kubectl patch envoyproxy envoy-proxy -n gateway-system --type=merge -p \
     '{"spec":{"provider":{"kubernetes":{"envoyService":{"loadBalancerSourceRanges":["<home-ip>/32"]}}}}}'
   ```

   Check that the inbound rules of the NLB security group allow only that CIDR on port 443

5. Point `*.eks.tomokon.net` at the NLB. Envoy Gateway creates the NLB for the `envoy-http` Gateway. Read its hostname:

   ```sh
   kubectl get service -n gateway-system \
     -l gateway.envoyproxy.io/owning-gateway-name=envoy-http \
     -o jsonpath='{.items[0].status.loadBalancer.ingress[0].hostname}'
   ```

   Then add a `CNAME` record from `*.eks.tomokon.net` to that hostname in Cloudflare, with the proxy turned off

## Development

```sh
# Lint
ansible-lint
kube-linter lint kustomize
terraform -chdir=terraform/eks fmt -check
terraform -chdir=terraform/eks validate

# Render one kustomization to check its output
kubectl kustomize kustomize/base/<component>/<dir>
kubectl kustomize kustomize/overlays/<cluster>/<component>/<dir>
```

CI runs only kube-linter, on PRs that touch `kustomize/**/*.yaml`. `.kube-linter.yaml` skips every `core/` directory because it holds upstream manifests.
