# envoy-routing-owui-o8-switch

Envoy Gateway routes for a hostname that Open WebUI (OWUI) and o8 share while we migrate from OWUI to o8. A browser with
the cookie `o8_route=always` gets o8, every other browser gets OWUI. `/o8/on` and `/o8/off` set and clear the cookie.

Only for environments running both apps. It contains routes, login checks, reference grants and the small nginx behind
`/o8` (`switchService`).

| environment | `private-ai-rag` `httpRoute` | this chart | o8's own route on the hostname |
|---|---|---|---|
| OWUI only | on | not installed | off |
| OWUI and o8 | on | **installed** | off |
| o8 only | off | removed | on |

## Works together with the private-ai-rag chart

That chart owns OWUI's routes (`/` and its public paths); this one adds routes next to them. Envoy uses the most specific
match over all of them: exact path, then longest path prefix, then most header matches. "`/` with the cookie" therefore
wins over "`/`".

Two rules follow:

- **Keep `paths.owuiPublic` equal to private-ai-rag's `ingress.oauth2Proxy.skipAuthPaths`.** A longer path beats the
  cookie, so a path missing here goes to OWUI even for o8 users.
- **No other chart may route plain `/` on this hostname.** With two equal matches the older route wins.

## Counting people, not open tabs

An open o8 tab polls all the time, so the o8 route's total says nothing about use. `o8PersonRequests` lists the requests
only a person causes (page opened or reloaded, composer opened, typing, message sent). They get a second rule on the same route, with the same
backend, cookie, login check and timeout, so Envoy counts them separately:

    envoy_cluster_upstream_rq_xx{envoy_cluster_name="httproute/<namespace>/<release>-o8/rule/1"}

Page loads are recognised by the header `Sec-Fetch-Dest: document` (Chrome 80+, Firefox 90+, Safari 16.4+; HTTPS only). A
browser without it still counts from the composer on. Not counted: moving between pages inside o8, and `/auth/...` pages,
which have their own route. Counted without a person: a browser restoring its tabs, or prefetching a page.

`rule/0` stays the catch-all. Rules are named by position: add new ones after these.

## Requirements

- Envoy Gateway (`HTTPRoute`, `ReferenceGrant`, `SecurityPolicy` CRDs), with a Gateway that accepts routes from the
  release namespace.
- An oauth2-proxy for the login check (`auth.backendRef`). The `envoy-cluster-gateway` chart brings this and the Gateway.
- The Gateway must drop client-sent `x-auth-request-*` headers and set `x-auth-request-redirect` (a ClientTrafficPolicy).

## Minimal values

```yaml
hostnames: [chat.example.com]
```

Everything else has a default. `cookie.domain` is needed when another hostname (e.g. o8's bench) is routed by the same
cookie. The path lists cover all of o8's pages and data sources; a path an older o8 doesn't have does no harm.

## Upgrading from 0.3

- The chart now runs the switch service itself, in the release's namespace. To keep your own: `switchService.create: false`
  and `backends.switch: {name: o8-switch, namespace: leverage, port: 8080}`. Otherwise remove the old one afterwards.
- The default path lists are longer; drop your overrides if they only added those paths.
