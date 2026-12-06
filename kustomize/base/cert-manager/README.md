# cert-manager

[cert-manager](https://cert-manager.io/docs/) issues and renews TLS certificates from `Certificate` resources. The `letsencrypt-cloudflare` ClusterIssuer gets them from Let's Encrypt and solves the DNS-01 challenge through the Cloudflare API.

## Secrets

The Secret below holds a sensitive value, so it stays out of this repository. Create it by hand before syncing `cert-manager-config`.

### cloudflare-api-token

Holds the Cloudflare API token that the `letsencrypt-cloudflare` ClusterIssuer uses to write the DNS-01 challenge records.

1. Create a Cloudflare API token with the `Zone - DNS - Edit` and `Zone - Zone - Read` permissions. See [Cloudflare API tokens](https://cert-manager.io/docs/configuration/acme/dns01/cloudflare/#api-tokens)
2. Store it:

   ```sh
   kubectl create secret generic cloudflare-api-token \
     --namespace cert-manager \
     --from-literal api-token='<token>'
   ```

3. Check that it exists:

   ```sh
   kubectl get secret cloudflare-api-token -n cert-manager
   ```
