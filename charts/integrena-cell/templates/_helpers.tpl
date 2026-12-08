{{/*
Standardized labels for every Integrena Utility Cell resource.
*/}}
{{- define "integrena-cell.labels" -}}
helm.sh/chart: {{ printf "%s-%s" .Chart.Name .Chart.Version | replace "+" "_" | trunc 63 | trimSuffix "-" }}
app.kubernetes.io/managed-by: {{ .Release.Service }}
app.kubernetes.io/part-of: integrena-cell
app.kubernetes.io/version: {{ .Chart.AppVersion | quote }}
app.kubernetes.io/instance: {{ .Release.Name }}
integrena.io/utility-id: {{ .Values.global.utilityId | quote }}
integrena.io/env: {{ .Values.global.env | quote }}
{{- with .Values.global.commonLabels }}
{{ toYaml . }}
{{- end }}
{{- end -}}

{{/*
Resolve immutable container image reference (digest-pinned when .digest is provided).
Precedence: global.airgapMirrorRegistry > image.registry > global.imageRegistry.
*/}}
{{- define "integrena-cell.image" -}}
{{- $mirror := (.airgapMirror | default "") | trimSuffix "/" -}}
{{- $imgReg := (.image.registry | default "") | trimSuffix "/" -}}
{{- $defaultReg := .registry | trimSuffix "/" -}}
{{- $resolvedReg := $defaultReg -}}
{{- if $mirror -}}
{{- $resolvedReg = $mirror -}}
{{- else if $imgReg -}}
{{- $resolvedReg = $imgReg -}}
{{- end -}}
{{- $repo := .image.repository -}}
{{- if .image.digest -}}
{{- printf "%s/%s@%s" $resolvedReg $repo .image.digest -}}
{{- else -}}
{{- printf "%s/%s:%s" $resolvedReg $repo .image.tag -}}
{{- end -}}
{{- end -}}

{{/*
Strict NERC-CIP / Kubernetes Restricted PodSecurityContext.
*/}}
{{- define "integrena-cell.podSecurityContext" -}}
runAsNonRoot: {{ .Values.security.runAsNonRoot }}
runAsUser: {{ .Values.security.runAsUser }}
runAsGroup: {{ .Values.security.runAsGroup }}
fsGroup: {{ .Values.security.fsGroup }}
seccompProfile:
  type: RuntimeDefault
{{- end -}}

{{/*
Strict NERC-CIP / Kubernetes Restricted ContainerSecurityContext.
*/}}
{{- define "integrena-cell.containerSecurityContext" -}}
allowPrivilegeEscalation: false
readOnlyRootFilesystem: {{ .Values.security.readOnlyRootFilesystem }}
runAsNonRoot: {{ .Values.security.runAsNonRoot }}
runAsUser: {{ .Values.security.runAsUser }}
runAsGroup: {{ .Values.security.runAsGroup }}
capabilities:
  drop:
    - ALL
seccompProfile:
  type: RuntimeDefault
{{- end -}}

{{/*
Shared CellSettings environment variables matching integrena-core CellSettings.from_env() 1:1.
*/}}
{{- define "integrena-cell.commonEnv" -}}
- name: INTEGRENA_UTILITY_ID
  value: {{ .Values.global.utilityId | quote }}
- name: INTEGRENA_ENV
  value: {{ .Values.global.env | quote }}
- name: INTEGRENA_CELL_ORG_UNIT_ID
  value: {{ .Values.global.cellOrgUnitId | quote }}
- name: INTEGRENA_TEMPORAL_ADDRESS
  value: {{ .Values.endpoints.temporalAddress | quote }}
- name: INTEGRENA_TEMPORAL_NAMESPACE
  value: {{ .Values.endpoints.temporalNamespace | quote }}
- name: INTEGRENA_KAFKA_BOOTSTRAP_SERVERS
  value: {{ .Values.endpoints.kafkaBootstrapServers | quote }}
- name: INTEGRENA_OBJECT_STORE_SCHEME
  value: {{ .Values.endpoints.objectStoreScheme | default "s3" | quote }}
- name: INTEGRENA_OBJECT_STORE_ENDPOINT
  value: {{ .Values.endpoints.objectStoreEndpoint | quote }}
- name: INTEGRENA_OBJECT_STORE_BUCKET
  value: {{ .Values.endpoints.objectStoreBucket | quote }}
- name: INTEGRENA_OBJECT_STORE_ALLOW_HTTP
  value: {{ .Values.endpoints.objectStoreAllowHttp | quote }}
- name: INTEGRENA_ICEBERG_REST_URI
  value: {{ .Values.endpoints.icebergRestUri | quote }}
- name: INTEGRENA_CLICKHOUSE_ENABLED
  value: {{ .Values.optionalComponents.clickhouseHotSink.enabled | quote }}
{{- if .Values.optionalComponents.clickhouseHotSink.enabled }}
- name: INTEGRENA_CLICKHOUSE_URL
  value: {{ .Values.endpoints.clickhouseUrl | quote }}
{{- end }}
- name: INTEGRENA_OIDC_ISSUER_URL
  value: {{ .Values.endpoints.oidcIssuerUrl | quote }}
- name: INTEGRENA_OIDC_JWKS_URI
  value: {{ .Values.endpoints.oidcJwksUri | quote }}
- name: INTEGRENA_OIDC_AUDIENCE
  value: {{ .Values.endpoints.oidcAudience | quote }}
- name: INTEGRENA_TRUSTED_PROXY_CIDRS
  value: {{ .Values.endpoints.trustedProxyCidrs | quote }}
{{- if .Values.authzManifest.enabled }}
- name: INTEGRENA_AUTHZ_MANIFEST_PATH
  value: "/etc/integrena/authz/manifest.json"
{{- end }}
- name: INTEGRENA_SECRETS_DIR
  value: "/var/run/integrena/secrets"
{{- if .Values.endpoints.otelExporterOtlpEndpoint }}
- name: OTEL_EXPORTER_OTLP_ENDPOINT
  value: {{ .Values.endpoints.otelExporterOtlpEndpoint | quote }}
{{- end }}
- name: INTEGRENA_DATABASE_URL
  valueFrom:
    secretKeyRef:
      name: {{ .Values.externalSecrets.databaseSecretName | quote }}
      key: database_url
{{- end -}}

{{/*
Optional imagePullSecrets stanza.
*/}}
{{- define "integrena-cell.imagePullSecrets" -}}
{{- if .Values.global.imagePullSecrets }}
imagePullSecrets:
{{- range .Values.global.imagePullSecrets }}
  - name: {{ . | quote }}
{{- end }}
{{- end }}
{{- end -}}
