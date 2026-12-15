{{- define "switch.name" -}}
{{- .Release.Name | trunc 50 | trimSuffix "-" -}}
{{- end }}

{{- define "switch.labels" -}}
helm.sh/chart: {{ printf "%s-%s" .Chart.Name .Chart.Version | trunc 63 | trimSuffix "-" }}
app.kubernetes.io/name: {{ .Chart.Name }}
app.kubernetes.io/instance: {{ .Release.Name }}
app.kubernetes.io/managed-by: {{ .Release.Service }}
{{- end }}

{{- /* parentRefs + hostnames, the same for every route */ -}}
{{- define "switch.attach" -}}
{{- if not .Values.parentRefs }}{{ fail "parentRefs is required" }}{{ end -}}
{{- if not .Values.hostnames }}{{ fail "hostnames is required" }}{{ end -}}
parentRefs:
  {{- toYaml .Values.parentRefs | nindent 2 }}
hostnames:
  {{- toYaml .Values.hostnames | nindent 2 }}
{{- end }}

{{- /* One rule. Args: root, paths (list), type, cookie (bool), backend (key in .Values.backends) */ -}}
{{- define "switch.rule" -}}
{{- $v := .root.Values -}}
{{- $b := get $v.backends .backend -}}
- matches:
  {{- range .paths }}
    - path:
        type: {{ $.type | default "PathPrefix" }}
        value: {{ . | quote }}
      {{- if $.cookie }}
      headers:
        - type: RegularExpression
          name: cookie
          value: {{ printf "(.*;\\s*)?%s=%s(\\s*;.*)?" (regexQuoteMeta $v.cookie.name) (regexQuoteMeta $v.cookie.value) | squote }}
      {{- end }}
  {{- end }}
  backendRefs:
    - name: {{ $b.name }}
      namespace: {{ $b.namespace }}
      port: {{ $b.port }}
  timeouts:
    request: {{ $v.requestTimeout }}
{{- end }}
