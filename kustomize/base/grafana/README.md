# Grafana

## Dashboards

Dashboards in `grafana/dashboards/` at the repository root are not deployed by Kustomize. Grafana Git Sync pulls them from `main` of this repository, configured in `git-sync-configmap.yaml`.

## Prerequisites

### Git Sync

Grafana's built-in [Git Sync](https://grafana.com/docs/grafana/latest/as-code/observability-as-code/git-sync/) requires a GitHub App and a Secret containing its credentials.

#### 1. Create a GitHub App

Create a GitHub App with the following permissions and install it on the repository:

| Permission     | Access          |
|----------------|-----------------|
| Contents       | Read and write  |
| Pull requests  | Read and write  |
| Webhooks       | Read and write  |
| Administration | Read-only       |
| Metadata       | Read-only       |

Note the **App ID**, **Installation ID**, and download the **private key** (.pem).

#### 2. Create the Secret

```sh
kubectl -n grafana create secret generic grafana-git-sync-secret \
  --from-literal=admin-password=<GRAFANA_ADMIN_PASSWORD> \
  --from-literal=github-app-id=<APP_ID> \
  --from-literal=github-installation-id=<INSTALLATION_ID> \
  --from-file=github-private-key=<PEM_FILE_PATH>
```
