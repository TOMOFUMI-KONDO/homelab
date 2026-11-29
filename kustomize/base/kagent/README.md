# Secrets

Secrets containing sensitive values are not managed by ArgoCD/Kustomize.
Create them manually on the cluster before syncing the relevant Application.

## discord-webhook-report

Used by the `daily-report` CronJob to post the agent-generated cluster
activity summary to Discord.

**Namespace:** `kagent`
**Required by:** `config/report-cronjob-daily.yaml`

This webhook should point at a **different channel** than the alert webhook
(`vm/discord-webhook`), so the report does not get mixed with alert noise.

### How to get the webhook URL

1. Open Discord → Server Settings → Integrations → Webhooks
2. Create a webhook for the channel that should receive the daily report
3. Copy the webhook URL

### Create the Secret

```sh
kubectl create secret generic discord-webhook-report \
  --namespace kagent \
  --from-literal url='https://discord.com/api/webhooks/<id>/<token>'
```

Verify:

```sh
kubectl get secret discord-webhook-report -n kagent
```

### Manually trigger the daily report

```sh
kubectl create job --from=cronjob/daily-report -n kagent daily-report-manual
kubectl logs -n kagent job/daily-report-manual -f
```
