# envoy-cluster-gateway

The part of Envoy Gateway that every cluster needs once, whichever apps run behind it:

- the public Gateway with its Envoy pods and load balancer
- the login check (an oauth2-proxy answering Envoy) and the login callback's route
- certificates, http -> https, timeouts, metrics
- header rules: client-sent login headers are dropped, and every response gets HSTS (one year, with subdomains)

It contains no app routes. Those come from each app's own chart, which attaches them to this Gateway.

## Requirements

- Envoy Gateway and its CRDs: the upstream chart `gateway-helm` (tested with v1.10.1). Install this chart into its namespace.
- An oauth2-proxy that already handles the login callback, with a Redis session store.
- A Secret named like `loginProxy.name` with that proxy's `client-id`, `client-secret` and `cookie-secret`.
- From certificate stage `issuing` on: cert-manager with Gateway API support switched on. The Gateway API CRDs have to
  exist before cert-manager starts.
- The Prometheus operator's CRDs, or `monitoring.enabled: false`.
- A public address that survives the load balancer, e.g. a reserved IP (`envoy.service`).

Start from [example-values.yaml](example-values.yaml). Install it once per cluster.

## Moving from nginx, side by side

Both controllers can run at the same time; DNS decides which one users reach.

| step | `certificates.stage` | what happens |
|---|---|---|
| 1. DNS points at nginx | `borrowed` | Envoy serves nginx's certificates, so it can be tested on the real hostnames |
| 2. DNS points at Envoy only | `issuing` | the Gateway's own certificates are requested, nginx's are still served |
| 3. all Certificates are Ready | `own` | the Gateway serves its own; it no longer reads nginx's |

- Don't go to `issuing` while DNS still has nginx's address: Let's Encrypt may ask nginx, which can't answer.
- Check that every Certificate is Ready before `own`: otherwise the Gateway points at a certificate that doesn't exist yet.
- Set `acmeToNginx.service` from step 1 until nginx is removed. nginx's certificates still renew after the DNS change,
  and that is how Let's Encrypt's checks reach nginx.

## Moving a cluster that already runs these objects

If Argo CD already manages a Gateway with the same names from plain files, take two steps:

1. Add this chart to the same Application, next to the files, with values that give the same objects. Wait until it is synced.
2. Remove the files.

In one step Argo CD may sync the emptied folder before it knows about the chart. It then deletes the Gateway with its
load balancer, and every hostname is down until the chart has recreated them.

The Gateway, GatewayClass and EnvoyProxy carry `Prune=false`, so Argo CD doesn't delete them when they disappear from
its sources. To remove them on purpose, delete them by hand. The other objects, such as the login proxy, policies and
certificates, are still pruned. Deleting the whole Application still deletes everything.

## What app charts rely on

| what | default |
|---|---|
| Gateway | `envoy-gw`, listener `https` |
| login check | Service `envoy-oauth2-proxy`, port 80 |

An app's namespace has to be in `gateway.allowedNamespaces`. Without it, its routes aren't accepted and its login checks
answer with a 500. **A route is public unless its chart adds a login check** (a SecurityPolicy).
