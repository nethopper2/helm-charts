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

{{- /* Header match for browsers with the o8 cookie */ -}}
{{- define "switch.cookie" -}}
- type: RegularExpression
  name: cookie
  value: {{ printf "(.*;\\s*)?%s=%s(\\s*;.*)?" (regexQuoteMeta .Values.cookie.name) (regexQuoteMeta .Values.cookie.value) | squote }}
{{- end }}

{{- /* One rule. Args: root, paths (list), type, cookie (bool), backend (key in .Values.backends) */ -}}
{{- define "switch.rule" -}}
{{- $v := .root.Values -}}
{{- $b := include "switch.backend" (dict "root" .root "backend" .backend) | fromYaml -}}
- matches:
  {{- range .paths }}
    - path:
        type: {{ $.type | default "PathPrefix" }}
        value: {{ . | quote }}
      {{- if $.cookie }}
      headers:
        {{- include "switch.cookie" $.root | nindent 8 }}
      {{- end }}
  {{- end }}
  backendRefs:
    - name: {{ $b.name }}
      namespace: {{ $b.namespace }}
      port: {{ $b.port }}
  timeouts:
    request: {{ $v.requestTimeout }}
{{- end }}

{{- /* One backend's name, namespace and port; "switch" is this chart's own Service unless switchService.create is off */ -}}
{{- define "switch.backend" -}}
{{- if and (eq .backend "switch") .root.Values.switchService.create -}}
{{- if .root.Values.backends.switch }}{{ fail "set either switchService.create or backends.switch, not both" }}{{ end -}}
{{- dict "name" (include "switch.name" .root) "namespace" .root.Release.Namespace "port" 8080 | toYaml -}}
{{- else -}}
{{- $b := get .root.Values.backends .backend -}}
{{- if not $b }}{{ fail (printf "backends.%s is required" .backend) }}{{ end -}}
{{- toYaml $b -}}
{{- end -}}
{{- end }}
