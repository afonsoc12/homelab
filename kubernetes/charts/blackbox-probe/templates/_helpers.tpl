{{- define "probe.name" -}}
{{- default (printf "probe-%s" (required "vantage is required" .Values.vantage)) .Values.nameOverride -}}
{{- end -}}

{{- define "probe.labels" -}}
app.kubernetes.io/name: blackbox-probe
app.kubernetes.io/instance: {{ include "probe.name" . }}
{{- end -}}

{{/* "true" when the pod has its credentials, so nothing crash-loops before they exist. */}}
{{- define "probe.workload" -}}
{{- $s := .Values.stringData | default dict -}}
{{- if and (eq .Values.client "gluetun") $s.WIREGUARD_PRIVATE_KEY $s.WIREGUARD_ADDRESSES -}}
true
{{- else if and (eq .Values.client "tailscale") $s.TS_CLIENT_SECRET -}}
true
{{- end -}}
{{- end -}}

{{- define "probe.active" -}}
{{- if eq .Values.client "none" -}}
{{- if .Values.enabled -}}true{{- end -}}
{{- else -}}
{{- include "probe.workload" . -}}
{{- end -}}
{{- end -}}

{{- define "probe.accessToken" -}}
{{- $s := .Values.stringData | default dict -}}
{{- if and (eq .Values.vantage "external") $s.CF_ACCESS_CLIENT_ID $s.CF_ACCESS_CLIENT_SECRET -}}true{{- end -}}
{{- end -}}

{{/* Regex alternation of full hostnames from a list of subdomains. */}}
{{- define "probe.hostRegex" -}}
{{- $domain := regexQuoteMeta .domain -}}
{{- $hosts := list -}}
{{- range .subdomains -}}{{- $hosts = append $hosts (printf "%s\\.%s" (regexQuoteMeta .) $domain) -}}{{- end -}}
{{- join "|" $hosts -}}
{{- end -}}

{{/*
A Probe over a fixed list of targets. Arguments: root, name, job, module, prober, check and targets.
Each target: {target, instance, app, namespace, hostname, onDemand}. Labels are set by relabelling on the target,
so that no address ends up in a label.
*/}}
{{- define "probe.static" -}}
---
apiVersion: monitoring.coreos.com/v1
kind: Probe
metadata:
  name: {{ include "probe.name" .root }}-{{ .name }}
  labels:
    {{- include "probe.labels" .root | nindent 4 }}
    release: prometheus-stack
spec:
  jobName: {{ .job }}
  module: {{ .module }}
  interval: {{ .root.Values.interval }}
  scrapeTimeout: {{ .root.Values.scrapeTimeout }}
  prober:
    url: {{ .prober | quote }}
  targets:
    staticConfig:
      static:
        {{- range .targets }}
        - {{ .target | quote }}
        {{- end }}
      labels:
        vantage: {{ .root.Values.vantage }}
        # Replaces the namespace of the Probe resource; targets without one get none.
        namespace: ""
        {{- with .check }}
        check: {{ . }}
        {{- end }}
      relabelingConfigs:
        {{- range $t := .targets }}
        {{- $match := regexQuoteMeta $t.target }}
        {{- range $label, $value := dict "instance" $t.instance "app" $t.app "namespace" $t.namespace "hostname" $t.hostname "on_demand" (ternary "true" "" (default false $t.onDemand)) }}
        {{- if $value }}
        - sourceLabels: [__param_target]
          regex: {{ $match | quote }}
          targetLabel: {{ $label }}
          replacement: {{ $value | quote }}
        {{- end }}
        {{- end }}
        {{- end }}
{{ end -}}

{{/*
A Probe over every Ingress in the cluster. Arguments: root, name, job, module, prober, keep and drop (host regexes),
hostOnly (probe the hostname instead of the URL, for ping).
*/}}
{{- define "probe.ingress" -}}
---
apiVersion: monitoring.coreos.com/v1
kind: Probe
metadata:
  name: {{ include "probe.name" .root }}-{{ .name }}
  labels:
    {{- include "probe.labels" .root | nindent 4 }}
    release: prometheus-stack
spec:
  jobName: {{ .job }}
  module: {{ .module }}
  interval: {{ .root.Values.interval }}
  scrapeTimeout: {{ .root.Values.scrapeTimeout }}
  prober:
    url: {{ .prober | quote }}
  targets:
    ingress:
      selector: {}
      namespaceSelector:
        any: true
      relabelingConfigs:
        # One probe per host: extra paths of an Ingress are the same site.
        - action: keep
          sourceLabels: [__meta_kubernetes_ingress_path]
          regex: /
        {{- with .keep }}
        - action: keep
          sourceLabels: [__tmp_ingress_address]
          regex: {{ . | quote }}
        {{- end }}
        {{- with .drop }}
        - action: drop
          sourceLabels: [__tmp_ingress_address]
          regex: {{ . | quote }}
        {{- end }}
        - sourceLabels: [__tmp_ingress_address]
          targetLabel: instance
        {{- if .hostOnly }}
        - sourceLabels: [__tmp_ingress_address]
          targetLabel: __param_target
        {{- end }}
        - sourceLabels: [__meta_kubernetes_ingress_label_app_kubernetes_io_instance]
          regex: (.+?)(?:-external)?
          targetLabel: app
        # Backends on the NAS, which is switched off on purpose at times.
        - sourceLabels: [__meta_kubernetes_ingress_label_host]
          regex: hoarder
          targetLabel: on_demand
          replacement: "true"
        - targetLabel: vantage
          replacement: {{ .root.Values.vantage }}
{{ end -}}
