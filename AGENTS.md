# AGENTS.md

This file provides guidance to coding agents when working with code in this repository.

## Project Overview

Kubernetes cluster bootstrap automation for a homelab. Ansible provisions bare-metal nodes and initializes the cluster. Kustomize + ArgoCD handle all post-bootstrap application deployments via GitOps.

- CNI: OVN-Kubernetes (kube-proxy is skipped)
- Container Runtime: containerd + runc
- Storage: Rook-Ceph
- Observability: Victoria Metrics + Grafana
- Gateway: Envoy Gateway (Gateway API)

## Commands

Run every command from the repository root.

```sh
# Ansible setup
pip install -r ansible/requirements.txt
ansible-galaxy collection install -r ansible/requirements.yml

# Run a playbook, optionally limited to one task group by tag
ansible-playbook -i ansible/inventory.yml ansible/playbooks/k8s/cluster_bootstrap.yml
ansible-playbook -i ansible/inventory.yml ansible/playbooks/k8s/cluster_bootstrap.yml --tags ovn_kubernetes

# Lint
ansible-lint
kube-linter lint kustomize

# Render one kustomization to check its output
kubectl kustomize kustomize/<component>/<dir>
```

CI runs only kube-linter, on PRs that touch `kustomize/**/*.yaml`. `.kube-linter.yaml` skips every `core/` directory because it holds upstream manifests.

## Architecture

### Two-phase deployment

1. Ansible phase installs containerd, runc, CNI plugins, kubeadm/kubelet/kubectl. Runs `kubeadm init` on the first control-plane node, then joins remaining nodes
2. ArgoCD phase starts once the cluster is up. Ansible does not install ArgoCD, so the first apply of `kustomize/argocd/core` and `kustomize/argocd/applications` is manual. From then on, the `argocd-applications` Application syncs `kustomize/argocd/applications/`, which holds every other Application

### Ansible layout

`ansible/inventory.yml` defines the `control_plane`, `worker` and `dns` groups, with per-group vars in `ansible/group_vars/`.

- `k8s/common`: shared node setup, run by every k8s playbook. Component versions are centralized in `ansible/roles/k8s/common/defaults/main.yml`
- `k8s/cluster_bootstrap`: `kubeadm init` + Helm + OVN-Kubernetes, run only on `control_plane[0]`
- `k8s/control_plane_join`, `k8s/worker_join`: `kubeadm join`
- `k8s/ceph_setup`: Rook-Ceph disk preparation, run on workers before `worker_join`
- `dns`: BIND server on the `dns` host. Its zone template `templates/db.j2` holds a CNAME record for every HTTPRoute hostname. A new HTTPRoute hostname needs an entry there and a bump of the SOA serial
- `cert`: CA and server certificate generation, not used

`roles_path` in `ansible.cfg` lists both `./ansible/roles` and `./ansible/roles/k8s`, so playbooks reference every role by its bare name. The paths are relative to the working directory, so `ansible-playbook` must run from the repository root.

### ArgoCD application registry

All Application manifests live in `kustomize/argocd/applications/` and are aggregated via its `kustomization.yaml`. Adding a component means creating its kustomize directory plus an Application YAML and adding it to this kustomization.

Every Application points at `targetRevision: main` of this repository. A change reaches the cluster only after the merge to `main`.

Each Application uses ServerSideApply with auto-prune and self-heal. The exception is `argocd-applications` itself, which has no `automated` sync policy. Observability components belong to the `observability` AppProject, the rest to `default`.

### Kustomize component layout

Most components split into directories, and each directory is registered as its own Application:

```text
kustomize/<component>/
├── core/     # Upstream installation resources (CRDs, operators, remote manifests)
├── config/   # Post-install configuration (CRs, policies, HTTPRoutes)
└── scrape/   # VictoriaMetrics scrape configuration (VMServiceScrape, VMPodScrape)
```

A component only carries the directories it needs. Exceptions to this layout:

- `victoria-metrics` adds `alert/` and `rules/`
- `grafana` and `os-image-repo` are flat, with a single `kustomization.yaml` at the component root
- `kubevirt/examples` is not registered as an Application

Upstream software is installed in one of two ways:

- Kustomize: `core/` references upstream manifests by remote URL with a pinned version, plus local patches
- Helm: the Application itself sets `chart` and `targetRevision`, with values inlined in `helm.values`. The component has no `core/` directory, so check the Application YAML before looking for one. envoy-gateway, kagent, node-exporter, otel-collector and tempo use this

No kustomization uses `helmCharts`.

### Grafana dashboards

Dashboards in `grafana/dashboards/` are not deployed by Kustomize. Grafana Git Sync pulls them from `main` of this repository, configured in `kustomize/grafana/git-sync-configmap.yaml`.

### Secrets

Sensitive Secrets are created by hand with `kubectl` and are not in this repository. `kustomize/README.md` lists the components that need one, and each component readme holds the creation steps.
