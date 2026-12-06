# kagent

[kagent](https://kagent.dev/docs/kagent) is a Kubernetes native framework for AI agents. An agent is an `Agent` resource that calls an LLM through a `ModelConfig` and uses tools served over MCP.

## Secrets

The Secrets below hold sensitive values, so they stay out of this repository. Create them by hand before syncing the Applications that use them.

### kagent-openai

Holds the OpenAI API key. A ModelConfig with the OpenAI provider names it in `apiKeySecret`. The ModelConfig that the chart creates from `providers.openAI` in the `kagent-core` values uses the chart default, which is this Secret name and key.

1. Create a secret key on the [OpenAI API keys](https://platform.openai.com/api-keys) page
2. Store it:

   ```sh
   kubectl create secret generic kagent-openai \
     --namespace kagent \
     --from-literal OPENAI_API_KEY='<api-key>'
   ```

3. Check that it exists:

   ```sh
   kubectl get secret kagent-openai -n kagent
   ```

### grafana-mcp

Holds the Grafana service account token that `kagent-grafana-mcp` uses to call the Grafana API. `grafana-mcp.grafana.secretRef` in the `kagent-core` values names it. The Deployment loads it through `envFrom`, so the key is the environment variable that [mcp-grafana](https://github.com/grafana/mcp-grafana) reads.

1. Open Grafana → Administration → Users and access → Service accounts. See [Grafana service accounts](https://grafana.com/docs/grafana/latest/administration/service-accounts/)
2. Create a service account with the `Viewer` role. `Viewer` covers the read-only tools the agents use. Grant a wider role only when an agent needs a write tool
3. Add a service account token to it
4. Store the token:

   ```sh
   kubectl create secret generic grafana-mcp \
     --namespace kagent \
     --from-literal GRAFANA_SERVICE_ACCOUNT_TOKEN='<token>'
   ```

5. Check that it exists:

   ```sh
   kubectl get secret grafana-mcp -n kagent
   ```

### discord-webhook-report

Holds the Discord webhook URL that the `daily-report` CronJob posts the report to. Point it at a different channel than the alert webhook `vm/discord-webhook`, so the report does not get mixed with alert noise.

1. Open Discord → Server Settings → Integrations → Webhooks
2. Create a webhook for the channel that should receive the daily report
3. Store its URL:

   ```sh
   kubectl create secret generic discord-webhook-report \
     --namespace kagent \
     --from-literal url='https://discord.com/api/webhooks/<id>/<token>'
   ```

4. Check that it exists:

   ```sh
   kubectl get secret discord-webhook-report -n kagent
   ```

## Daily report

The `daily-report` CronJob in `config/report-cronjob-daily.yaml` runs at 20:00 Asia/Tokyo. It asks `report-agent` for a summary of the cluster activity and posts it to Discord.

To run it now:

```sh
kubectl create job --from=cronjob/daily-report -n kagent daily-report-manual
kubectl logs -n kagent job/daily-report-manual -f
```
