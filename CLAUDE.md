# Coding Agent Guideline

## Project Overview

Kubernetes cluster bootstrap automation. Ansible provisions bare-metal nodes and initializes the cluster; Kustomize + ArgoCD handle all post-bootstrap application deployments via GitOps.

- CNI: OVN-Kubernetes (kube-proxy is skipped)
- Container Runtime: containerd + runc
- Storage: Rook-Ceph
- Observability: Victoria Metrics + Grafana
- Gateway: Envoy Gateway (Gateway API)

## Architecture

### Two-phase deployment

1. Ansible phase installs containerd, runc, CNI plugins, kubeadm/kubelet/kubectl. Runs `kubeadm init` on the first control-plane node, then joins remaining nodes.
2. ArgoCD phase starts once the cluster is up. ArgoCD Applications defined in `kustomize/argocd/applications/` sync all components from this repo's `kustomize/` directory.

### Ansible role structure

```text
ansible/roles/
├── cert/                    # CA and server certificate generation (not used)
└── k8s/
    ├── common/              # Shared node setup (packages, runtime, kernel modules)
    ├── cluster_bootstrap/   # kubeadm init + Helm + OVN-Kubernetes
    ├── control_plane_join/  # kubeadm join for control-plane nodes
    ├── worker_join/         # kubeadm join for worker nodes
    └── ceph_setup/          # Rook-Ceph disk preparation
```

`roles_path` in `ansible.cfg` at the repository root lists both `./ansible/roles` and `./ansible/roles/k8s`, so playbooks reference every role by its bare name regardless of the subdirectory. Relative paths resolve against the working directory, so run `ansible-playbook` from the repository root.

Component versions are centralized in `ansible/roles/k8s/common/defaults/main.yml`.

### ArgoCD application registry

All ArgoCD Application manifests live in `kustomize/argocd/applications/` and are aggregated via `kustomization.yaml`. Adding a new component means creating its kustomize directory plus an Application YAML and adding it to this kustomization.

### Kustomize component layout

Each component follows a `core/` + `config/` + `scrape/` split:

```text
kustomize/<component>/
├── core/              # Installation resources (CRDs, operators, base manifests)
│   └── kustomization.yaml
├── config/            # Post-install configuration (CRs, policies)
│   └── kustomization.yaml
└── scrape/            # VictoriaMetrics scrape configuration (VMServiceScrape, VMPodScrape)
    └── kustomization.yaml
```

A component only carries the directories it needs. Each one is registered as a separate ArgoCD Application with ServerSideApply, auto-prune, and self-heal enabled.
