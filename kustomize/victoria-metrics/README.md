# Secrets

Secrets containing sensitive values are not managed by ArgoCD/Kustomize.
Create them manually on the cluster before syncing the relevant Application.

## discord-webhook

Used by VMAlertmanager to send alert notifications to Discord.

**Namespace:** `vm`  
**Required by:** `alert/`

### How to get the webhook URL

1. Open Discord → Server Settings → Integrations → Webhooks
2. Create a webhook (or use an existing one) for the channel you want alerts in
3. Copy the webhook URL

### Create the Secret

```sh
kubectl create secret generic discord-webhook \
  --namespace vm \
  --from-literal url='https://discord.com/api/webhooks/<id>/<token>'
```

Verify:

```sh
kubectl get secret discord-webhook -n vm
```
