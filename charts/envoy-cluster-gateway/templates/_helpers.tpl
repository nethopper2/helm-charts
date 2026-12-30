{{- define "ecg.labels" -}}
helm.sh/chart: {{ printf "%s-%s" .Chart.Name .Chart.Version | trunc 63 | trimSuffix "-" }}
app.kubernetes.io/name: {{ .Chart.Name }}
app.kubernetes.io/instance: {{ .Release.Name }}
app.kubernetes.io/managed-by: {{ .Release.Service }}
{{- end }}

{{- /* certificates.stage, checked. Every template using certificates goes through here. */ -}}
{{- define "ecg.stage" -}}
{{- $c := .Values.certificates -}}
{{- if not (has $c.stage (list "borrowed" "issuing" "own")) }}{{ fail "certificates.stage must be borrowed, issuing or own" }}{{ end -}}
{{- if and (ne $c.stage "own") (not $c.borrowed) }}{{ fail (printf "certificates.borrowed is required in stage %s" $c.stage) }}{{ end -}}
{{- if and (ne $c.stage "borrowed") (not $c.own) }}{{ fail (printf "certificates.own is required in stage %s" $c.stage) }}{{ end -}}
{{- $seen := dict -}}
{{- range $c.borrowed }}
{{- if or (not .namespace) (not .secrets) }}{{ fail "every certificates.borrowed entry needs a namespace and secrets" }}{{ end }}
{{- if hasKey $seen .namespace }}{{ fail (printf "certificates.borrowed lists namespace %s twice" .namespace) }}{{ end }}
{{- $_ := set $seen .namespace true }}
{{- end -}}
{{- $seen = dict -}}
{{- range $c.own }}
{{- if or (not .name) (not .dnsNames) }}{{ fail "every certificates.own entry needs a name and dnsNames" }}{{ end }}
{{- if hasKey $seen .name }}{{ fail (printf "certificates.own lists %s twice" .name) }}{{ end }}
{{- $_ := set $seen .name true }}
{{- end -}}
{{- $c.stage -}}
{{- end }}

{{- /* The Gateway API defaults are written out, or Argo CD may show a permanent diff. */ -}}
{{- define "ecg.parentRef" -}}
- group: gateway.networking.k8s.io
  kind: Gateway
  name: {{ .root.Values.gateway.name }}
  sectionName: {{ .listener }}
{{- end }}

{{- define "ecg.backendRef" -}}
- group: ""
  kind: Service
  name: {{ required "a service needs a name" .name }}
  namespace: {{ required "a service needs a namespace" .namespace }}
  port: {{ required "a service needs a port" .port }}
  weight: 1
{{- end }}

{{- /* Lets this chart's routes send traffic to one Service in another namespace. Args: root, name, service */ -}}
{{- define "ecg.serviceGrant" -}}
{{- if ne .service.namespace .root.Release.Namespace }}
---
apiVersion: gateway.networking.k8s.io/v1
kind: ReferenceGrant
metadata:
  name: {{ .name }}
  namespace: {{ .service.namespace }}
  labels:
    {{- include "ecg.labels" .root | nindent 4 }}
spec:
  from:
    - group: gateway.networking.k8s.io
      kind: HTTPRoute
      namespace: {{ .root.Release.Namespace }}
  to:
    - group: ""
      kind: Service
      name: {{ .service.name }}
{{- end }}
{{- end }}

{{- /* oauth2-proxy's config file: defaults < provider defaults < config < what this chart depends on */ -}}
{{- define "ecg.loginProxyConfig" -}}
{{- $l := .Values.loginProxy -}}
{{- if not (hasKey $l.providerDefaults $l.provider) }}{{ fail (printf "loginProxy.provider must be one of: %s" (keys $l.providerDefaults | sortAlpha | join ", ")) }}{{ end -}}
{{- if not $l.callback.hostnames }}{{ fail "loginProxy.callback.hostnames is required" }}{{ end -}}
{{- if not $l.cookieDomains }}{{ fail "loginProxy.cookieDomains is required" }}{{ end -}}
{{- if not $l.config.email_domains }}{{ fail "loginProxy.config.email_domains is required (who may log in)" }}{{ end -}}
{{- $fixed := dict
  "cookie_domains" $l.cookieDomains
  "redirect_url" (printf "https://%s/oauth2/callback" (first $l.callback.hostnames))
  "upstreams" "static://200"
  "ping_path" "/oauth2/envoy-ping"
  "ready_path" "/oauth2/envoy-ready" -}}
{{- range $key := concat (keys $fixed) (list "client_id" "client_secret" "cookie_secret" "http_address" "proxy_prefix" "redis_connection_url" "session_store_type") }}
{{- if hasKey $l.config $key }}{{ fail (printf "loginProxy.config.%s can't be set: this chart sets it, or it comes from the Secret" $key) }}{{ end }}
{{- end -}}
{{- $config := dict "whitelist_domains" $l.cookieDomains -}}
{{- range $layer := list $l.defaults (get $l.providerDefaults $l.provider) $l.config $fixed }}
{{- range $key, $value := $layer }}{{ $_ := set $config $key $value }}{{ end }}
{{- end -}}
{{- range $key, $value := $config }}
{{- if not (kindIs "invalid" $value) }}
{{ $key }} = {{ toRawJson $value }}
{{- end }}
{{- end }}
{{- end }}

{{/* For the objects whose loss takes down every hostname: Argo CD reports them as removed but doesn't delete them. */}}
{{- define "ecg.keep" -}}
argocd.argoproj.io/sync-options: Prune=false
{{- end }}
