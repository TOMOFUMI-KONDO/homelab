# grafana

[Grafana](https://grafana.com/docs/grafana/latest/) queries data sources and shows the results on dashboards.

## Dashboards

Dashboards in `grafana/dashboards/` at the repository root are not deployed by Kustomize. Grafana [Git Sync](https://grafana.com/docs/grafana/latest/as-code/observability-as-code/git-sync/) pulls them from `main` of this repository, configured in `git-sync-configmap.yaml`. The `grafana-git-sync-setup` Job in `git-sync-setup-job.yaml` registers that connection after every sync.

## Secrets

The Secret below holds sensitive values, so it stays out of this repository. Create it by hand before syncing `grafana`.

### grafana-git-sync-secret

Holds the Grafana admin password and the credentials of the GitHub App that Git Sync uses. The Grafana Deployment reads `admin-password`. The setup Job reads every key.

1. Create a GitHub App with the following permissions and install it on this repository:

   | Permission     | Access          |
   |----------------|-----------------|
   | Contents       | Read and write  |
   | Pull requests  | Read and write  |
   | Webhooks       | Read and write  |
   | Administration | Read-only       |
   | Metadata       | Read-only       |

2. Note the App ID and the Installation ID, and download the private key `.pem`
3. Store them with an admin password of your choice:

   ```sh
   kubectl create secret generic grafana-git-sync-secret \
     --namespace grafana \
     --from-literal admin-password='<admin-password>' \
     --from-literal github-app-id='<app-id>' \
     --from-literal github-installation-id='<installation-id>' \
     --from-file github-private-key='<pem-file-path>'
   ```

4. Check that it exists:

   ```sh
   kubectl get secret grafana-git-sync-secret -n grafana
   ```
