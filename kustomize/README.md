# kustomize

Kustomize manifests deployed via ArgoCD to three clusters: the bare-metal homelab, AWS EKS and Sakura Cloud.

## Layout

```text
kustomize/
├── base/<component>/<dir>/          # Manifests shared by every cluster
└── overlays/
    ├── homelab/<component>/<dir>/   # Homelab-only components and patches
    ├── eks/<component>/<dir>/       # EKS-only components and patches
    └── sakura/<component>/<dir>/    # Sakura Cloud-only components and patches
```

### Component Layout

Most components split into directories, and each directory is registered as its own Application:

```text
<component>/
├── core/     # Upstream installation resources (CRDs, operators, remote manifests)
├── config/   # Post-install configuration (CRs, policies, HTTPRoutes)
└── o11y/     # VictoriaMetrics scrape and alert configuration (VMServiceScrape, VMPodScrape, VMNodeScrape, VMRule)
```

Upstream software is installed in one of two ways:

- Kustomize: `core/` references upstream manifests by remote URL with a pinned version, plus local patches
- Helm: the Application itself sets `chart` and `targetRevision`, with values inlined in `helm.values`. The component has no `core/` directory, so check the Application YAML before looking for one

No kustomization uses `helmCharts`.

### Labels

Each resource carries the [recommended labels](https://kubernetes.io/docs/concepts/overview/working-with-objects/common-labels/), split by where they are set:

| Label | Set in | Value |
| ------- | -------- | ------- |
| `managed-by` | `kustomization.yaml` | `kustomize` |
| `part-of` | `kustomization.yaml` | Component directory name, such as `victoria-metrics` |
| `name` | Each manifest | Software the resource belongs to or targets, such as `vm-single` |
| `component` | Each manifest | Role of the resource in that software, such as `database` or `scrape` |

Every key has the `app.kubernetes.io/` prefix.

- A kustomization that pulls upstream manifests sets only `managed-by`, so it does not overwrite the upstream `part-of`
- A kustomization never sets `includeSelectors`. Write selectors and pod template labels in the manifest

## ArgoCD Application Registry

Each cluster runs its own ArgoCD and syncs its own registry:

- `base/argocd/applications/`: Applications shared by every cluster. Their paths point at `base/`
- `overlays/<cluster>/argocd/applications/`: takes the base registry as a resource, adds the cluster-only Applications and patches `spec.source.path` of every Application that has an overlay

The `argocd-applications` Application syncs the registry of its own cluster. Adding a component means creating its kustomize directory plus an Application YAML and adding it to the right registry's `kustomization.yaml`. Keep Application names identical across clusters.

Each component has its own AppProject, named after its kustomize directory and defined at the top of its Application YAML. The AppProject allows only the source repositories, the destination namespaces and the cluster-scoped kinds that its Applications render. A new namespace or cluster-scoped kind in a component, such as a CRD that a chart upgrade adds, needs an entry in its AppProject, or the sync fails.

Each Application uses ServerSideApply with auto-prune and self-heal. The exception is `argocd-applications` itself, which syncs automatically with self-heal but without prune. Removing an Application from Git needs a manual sync of `argocd-applications` with prune.

## Secrets

Some components require manual setup before the ArgoCD Application is synced, e.g. secrets containing sensitive values. These Secrets are created by hand with `kubectl` in every cluster and are not in this repository.

| Component | Document |
| ----------- | ---------- |
| cert-manager | [base/cert-manager/README.md](base/cert-manager/README.md#secrets) |
| victoria-metrics | [base/victoria-metrics/README.md](base/victoria-metrics/README.md#secrets) |
| grafana | [base/grafana/README.md](base/grafana/README.md#secrets) |
| kagent | [base/kagent/README.md](base/kagent/README.md#secrets) |
