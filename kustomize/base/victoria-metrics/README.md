# victoria-metrics

VictoriaMetrics stores and queries metrics, evaluates rules over them and sends alerts. The [VictoriaMetrics operator](https://docs.victoriametrics.com/operator/) runs each part from a custom resource.

## Secrets

The Secret below holds a sensitive value, so it stays out of this repository. Create it by hand before syncing `victoria-metrics-config`.

### discord-webhook

Holds the Discord webhook URL that VMAlertmanager posts alerts to. `config/alertmanager-config.yaml` reads it.

1. Open Discord → Server Settings → Integrations → Webhooks
2. Create a webhook for the channel that should receive alerts, or reuse an existing one
3. Store its URL:

   ```sh
   kubectl create secret generic discord-webhook \
     --namespace vm \
     --from-literal url='https://discord.com/api/webhooks/<id>/<token>'
   ```

4. Check that it exists:

   ```sh
   kubectl get secret discord-webhook -n vm
   ```
