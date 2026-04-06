# Coding Agent Guideline

## Project Overview

Kubernetes cluster bootstrap automation. Ansible provisions bare-metal nodes and initializes the cluster; Kustomize + ArgoCD handle all post-bootstrap application deployments via GitOps.

- **CNI**: OVN-Kubernetes (kube-proxy is skipped)
- **Container Runtime**: containerd + runc
- **Storage**: Rook-Ceph
- **Observability**: Victoria Metrics + Grafana
- **Gateway**: Envoy Gateway (Gateway API)

## Architecture

### Two-phase deployment

1. **Ansible phase**: Installs containerd, runc, CNI plugins, kubeadm/kubelet/kubectl. Runs `kubeadm init` on the first control-plane node, then joins remaining nodes.
2. **ArgoCD phase**: Once the cluster is up, ArgoCD Applications (defined in `kustomize/argocd/applications/`) sync all components from this repo's `kustomize/` directory.

### Kustomize component layout

Each component follows a `core/` + `config/` split:

```text
kustomize/<component>/
├── core/              # Installation resources (CRDs, operators, base manifests)
│   └── kustomization.yaml
└── config/            # Post-install configuration (CRs, policies, scrape configs)
    └── kustomization.yaml
```

Both are registered as separate ArgoCD Applications with ServerSideApply, auto-prune, and self-heal enabled.

### Ansible role structure

```text
ansible/roles/
├── common/              # Shared node setup (packages, runtime, kernel modules)
├── cluster_bootstrap/   # kubeadm init + Helm + OVN-Kubernetes
├── control_plane_join/  # kubeadm join for control-plane nodes
├── worker_join/         # kubeadm join for worker nodes
├── cert/                # CA and server certificate generation (not used)
└── ceph_setup/          # Rook-Ceph disk preparation
```

Component versions are centralized in `ansible/roles/common/defaults/main.yml`.

### ArgoCD application registry

All ArgoCD Application manifests live in `kustomize/argocd/applications/` and are aggregated via `kustomization.yaml`. Adding a new component means creating its kustomize directory plus an Application YAML and adding it to this kustomization.
