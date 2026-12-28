# homelab

Bootstrap automation for a homelab Kubernetes platform with two deploy targets: a bare-metal cluster at home and an AWS EKS cluster.

- `ansible/`: provisions the homelab nodes and initializes the cluster with kubeadm. See [ansible/README.md](ansible/README.md)
- `terraform/github-actions/`: creates the IAM roles that the Terraform CI uses. See [terraform/README.md](terraform/README.md#ci-iam-roles)
- `terraform/eks/`: creates the EKS cluster. See [terraform/README.md](terraform/README.md)
- `kustomize/`: manifests for every post-bootstrap component, synced by ArgoCD. See [kustomize/README.md](kustomize/README.md)
- `grafana/dashboards/`: Grafana dashboards, pulled by Grafana Git Sync. See [kustomize/base/grafana/README.md](kustomize/base/grafana/README.md#dashboards)

## Tech Stack

| Layer | homelab | eks |
| --- | --- | --- |
| Provisioning | Ansible + kubeadm | Terraform, EKS Auto Mode |
| CNI | Cilium, replacing kube-proxy | Amazon VPC CNI |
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

2. Set up the BIND server

   ```sh
   ansible-playbook -i ansible/inventories/homelab ansible/dns.yml -K
   ```

3. Bootstrap the cluster and join the nodes

   ```sh
   ansible-playbook -i ansible/inventories/homelab ansible/k8s.yml -K
   ```

4. Install ArgoCD and register the Applications. Ansible does not install ArgoCD, so this first apply is manual

   ```sh
   kubectl apply --server-side -k kustomize/base/argocd/core
   kubectl apply --server-side -k kustomize/overlays/homelab/argocd/applications
   ```

5. Create the Secrets listed in [kustomize/README.md](kustomize/README.md#secrets)

### EKS Cluster

1. Create the cluster and write its credentials to `~/.kube/config`. See [terraform/README.md](terraform/README.md#create-the-cluster)

2. Install ArgoCD and register the Applications

   ```sh
   kubectl apply --server-side -k kustomize/base/argocd/core
   kubectl apply --server-side -k kustomize/overlays/eks/argocd/applications
   ```

3. Create the Secrets listed in [kustomize/README.md](kustomize/README.md#secrets)

4. Allow the allowed source CIDRs to reach the NLB. The CIDRs stay out of Git, so Git holds the placeholder `192.0.2.1/32` and the NLB accepts no client until this patch. Patch them by hand, again whenever they change, and again whenever the `envoy-proxy` EnvoyProxy is recreated

   ```sh
   kubectl patch envoyproxy envoy-proxy -n gateway-system --type=merge -p \
     '{"spec":{"provider":{"kubernetes":{"envoyService":{"loadBalancerSourceRanges":["<cidr>", "<cidr>"]}}}}}'
   ```

   Check that the inbound rules of the NLB security group allow only those CIDRs on port 443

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

CI runs kube-linter on PRs that touch `kustomize/**/*.yaml`. `.kube-linter.yaml` skips every `core/` directory because it holds upstream manifests.

CI also plans `terraform/eks/` on PRs that touch it, and applies it on pushes to `main`. See [terraform/README.md](terraform/README.md#cicd).
