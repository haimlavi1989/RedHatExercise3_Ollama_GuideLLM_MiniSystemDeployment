{{/*
Expand the name of the chart.
*/}}
{{- define "ollama-guidellm.name" -}}
{{- default .Chart.Name .Values.nameOverride | trunc 63 | trimSuffix "-" }}
{{- end }}

{{/*
Create a default fully qualified app name.
*/}}
{{- define "ollama-guidellm.fullname" -}}
{{- if .Values.fullnameOverride }}
{{- .Values.fullnameOverride | trunc 63 | trimSuffix "-" }}
{{- else }}
{{- $name := default .Chart.Name .Values.nameOverride }}
{{- if contains $name .Release.Name }}
{{- .Release.Name | trunc 63 | trimSuffix "-" }}
{{- else }}
{{- printf "%s-%s" .Release.Name $name | trunc 63 | trimSuffix "-" }}
{{- end }}
{{- end }}
{{- end }}

{{/*
Create chart name and version as used by the chart label.
*/}}
{{- define "ollama-guidellm.chart" -}}
{{- printf "%s-%s" .Chart.Name .Chart.Version | replace "+" "_" | trunc 63 | trimSuffix "-" }}
{{- end }}

{{/*
Common labels
*/}}
{{- define "ollama-guidellm.labels" -}}
helm.sh/chart: {{ include "ollama-guidellm.chart" . }}
{{ include "ollama-guidellm.selectorLabels" . }}
{{- if .Chart.AppVersion }}
app.kubernetes.io/version: {{ .Chart.AppVersion | quote }}
{{- end }}
app.kubernetes.io/managed-by: {{ .Release.Service }}
{{- with .Values.commonLabels }}
{{ toYaml . }}
{{- end }}
{{- end }}

{{/*
Selector labels
*/}}
{{- define "ollama-guidellm.selectorLabels" -}}
app.kubernetes.io/name: {{ include "ollama-guidellm.name" . }}
app.kubernetes.io/instance: {{ .Release.Name }}
{{- end }}

{{/*
GuideLLM specific labels
*/}}
{{- define "ollama-guidellm.guidellm.labels" -}}
helm.sh/chart: {{ include "ollama-guidellm.chart" . }}
{{ include "ollama-guidellm.guidellm.selectorLabels" . }}
{{- if .Chart.AppVersion }}
app.kubernetes.io/version: {{ .Chart.AppVersion | quote }}
{{- end }}
app.kubernetes.io/managed-by: {{ .Release.Service }}
app.kubernetes.io/component: benchmarking
{{- with .Values.commonLabels }}
{{ toYaml . }}
{{- end }}
{{- end }}

{{/*
GuideLLM selector labels
*/}}
{{- define "ollama-guidellm.guidellm.selectorLabels" -}}
app.kubernetes.io/name: guidellm
app.kubernetes.io/instance: {{ .Release.Name }}
{{- end }}

{{/*
GuideLLM fullname
*/}}
{{- define "ollama-guidellm.guidellm.fullname" -}}
{{- printf "%s-guidellm" (include "ollama-guidellm.fullname" .) | trunc 63 | trimSuffix "-" }}
{{- end }}

{{/*
Ollama service name
IMPORTANT: The actual service created by Ollama subchart uses the release name directly,
not <release-name>-ollama. This helper was incorrect in initial implementation.
The real service name is just: .Release.Name
For example: ollama-guidellm → service: ollama-guidellm
*/}}
{{- define "ollama-guidellm.ollama.servicename" -}}
{{- .Release.Name | trunc 63 | trimSuffix "-" }}
{{- end }}

{{/*
Ollama URL for GuideLLM
CORRECTED: Uses actual service name (release name without -ollama suffix)
*/}}
{{- define "ollama-guidellm.ollama.url" -}}
{{- if .Values.guidellm.env.ollamaUrl }}
{{- .Values.guidellm.env.ollamaUrl }}
{{- else }}
{{- printf "http://%s:11434" .Release.Name }}
{{- end }}
{{- end }}

{{/*
Create the name of the service account to use
*/}}
{{- define "ollama-guidellm.serviceAccountName" -}}
{{- if .Values.serviceAccount.create }}
{{- default (include "ollama-guidellm.fullname" .) .Values.serviceAccount.name }}
{{- else }}
{{- default "default" .Values.serviceAccount.name }}
{{- end }}
{{- end }}

