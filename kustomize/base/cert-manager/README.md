# cert-manager

Issues the wildcard certificate of the Envoy Gateway listener from Let's Encrypt. The `letsencrypt-cloudflare` ClusterIssuer solves the DNS-01 challenge through the Cloudflare API.

## Setup

Create a Cloudflare API token with the `Zone - DNS - Edit` and `Zone - Zone - Read` permissions. See [Cloudflare API tokens](https://cert-manager.io/docs/configuration/acme/dns01/cloudflare/#api-tokens).

Store it before syncing `cert-manager-config`:

```sh
kubectl create secret generic cloudflare-api-token \
  --namespace cert-manager \
  --from-literal=api-token=<token>
```
