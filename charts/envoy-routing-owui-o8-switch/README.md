# envoy-routing-owui-o8-switch

Envoy Gateway routes for a hostname that Open WebUI (OWUI) and o8 share while we migrate from OWUI to o8. A browser with
the cookie `o8_route=always` gets o8, every other browser gets OWUI. `/o8/on` and `/o8/off` set and clear the cookie.

Only for environments running both apps. It contains routes, login checks and reference grants, no pods: the `o8-switch`
service behind `/o8` is deployed separately.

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

## Requirements

- Envoy Gateway (`HTTPRoute`, `ReferenceGrant`, `SecurityPolicy` CRDs), with a Gateway that accepts routes from the
  release namespace.
- An oauth2-proxy for the login check (`auth.backendRef`).
- The Gateway must drop client-sent `x-auth-request-*` headers and set `x-auth-request-redirect` (a ClientTrafficPolicy).

## Minimal values

```yaml
hostnames: [azure-dev2.kaops.dev]
parentRefs:
  - {name: envoy-gw, namespace: envoy-gateway-system, sectionName: https}
```

The path lists depend on the o8 version and the data sources in use, see `values.yaml`.
