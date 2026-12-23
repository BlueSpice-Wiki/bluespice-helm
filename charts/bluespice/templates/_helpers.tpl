{{/*
Expand the name of the chart.
*/}}
{{- define "bluespice.name" -}}
{{- default .Chart.Name .Values.nameOverride | trunc 63 | trimSuffix "-" -}}
{{- end -}}

{{/*
Create a default fully qualified app name.
*/}}
{{- define "bluespice.fullname" -}}
{{- if .Values.fullnameOverride -}}
{{- .Values.fullnameOverride | trunc 63 | trimSuffix "-" -}}
{{- else -}}
{{- $name := default .Chart.Name .Values.nameOverride -}}
{{- if contains $name .Release.Name -}}
{{- .Release.Name | trunc 63 | trimSuffix "-" -}}
{{- else -}}
{{- printf "%s-%s" .Release.Name $name | trunc 63 | trimSuffix "-" -}}
{{- end -}}
{{- end -}}
{{- end -}}

{{/*
Create chart name and version string.
*/}}
{{- define "bluespice.chart" -}}
{{- printf "%s-%s" .Chart.Name .Chart.Version | replace "+" "_" | trunc 63 | trimSuffix "-" -}}
{{- end -}}

{{/*
Common labels applied to chart-scoped resources.
*/}}
{{- define "bluespice.labels" -}}
helm.sh/chart: {{ include "bluespice.chart" . }}
{{ include "bluespice.selectorLabels" . }}
{{- if .Chart.AppVersion }}
app.kubernetes.io/version: {{ .Chart.AppVersion | quote }}
{{- end }}
app.kubernetes.io/managed-by: {{ .Release.Service }}
{{- end -}}

{{/*
Selector labels (kept small to satisfy label length rules).
*/}}
{{- define "bluespice.selectorLabels" -}}
app.kubernetes.io/name: {{ include "bluespice.name" . }}
app.kubernetes.io/instance: {{ .Release.Name }}
{{- end -}}

{{/*
Creates list from merged extraVolumeMounts with global,
  filters null (disabled) mounts.
Use: $var := include "bluespice.extraVolumeMounts" (list $ $value) | fromYamlArray
*/}}
{{- define "bluespice.extraVolumeMounts" -}}
{{- $global := default dict (index . 0).Values.global.extraVolumeMounts }}
{{- $extra := default dict (index . 1).extraVolumeMounts }}
{{- $merged := mustMergeOverwrite (dict) $extra $global }}
{{- $items := list }}
{{- range $name, $mount := $merged -}}
{{- if $mount -}}
  {{- $n := mustMergeOverwrite (dict "name" $name) $mount }}
  {{- $items = append $items $n }}
{{- end }}
{{- end }}
{{ toYaml $items }}
{{- end -}}

{{/*
Creates list from merged extraVolumes with global,
  filters null (disabled) volumes.
Use: $var := include "bluespice.extraVolumes" (list $ $value) | fromYamlArray
*/}}
{{- define "bluespice.extraVolumes" -}}
{{- $global := default dict (index . 0).Values.global.extraVolumes }}
{{- $extra := default dict (index . 1).extraVolumes }}
{{- $merged := mustMergeOverwrite (dict) $extra $global }}
{{- $items := list }}
{{- range $name, $mount := $merged -}}
{{- if $mount -}}
  {{- $n := mustMergeOverwrite (dict "name" $name) $mount }}
  {{- $items = append $items $n }}
{{- end }}
{{- end }}
{{ toYaml $items }}
{{- end -}}


{{/*
AI services (chat, ai, aiDatabase) are only rendered when ai.enabled is true
and their own entry is enabled. For every other service this returns "true",
so existing services keep their current behaviour.
Use: include "bluespice.aiGate" (list $ $key $value)
*/}}
{{- define "bluespice.aiGate" -}}
{{- $root := index . 0 -}}
{{- $key := index . 1 -}}
{{- $value := default dict (index . 2) -}}
{{- if has $key (list "chat" "ai" "aiDatabase") -}}
{{- if and (dig "enabled" false (default dict $root.Values.ai)) $value.enabled -}}true{{- end -}}
{{- else -}}true{{- end -}}
{{- end -}}

{{/*
Returns "true" when the named AI service is rendered.
Use: include "bluespice.aiServiceEnabled" (list $ "chat")
*/}}
{{- define "bluespice.aiServiceEnabled" -}}
{{- $root := index . 0 -}}
{{- $key := index . 1 -}}
{{- $services := ternary $root.Values.statefulBackendServices $root.Values.statelessbackendServices (eq $key "aiDatabase") -}}
{{- $value := index (default dict $services) $key -}}
{{- if $value -}}{{- include "bluespice.aiGate" (list $root $key $value) -}}{{- end -}}
{{- end -}}

{{/*
"true" when the ai pod is pinned to the wiki pod's node: ai enabled, no own
affinity, and colocateWithWiki true, or auto in combined (RWO) mode.
Use: $colocate := include "bluespice.aiColocatedWithWiki" $
*/}}
{{- define "bluespice.aiColocatedWithWiki" -}}
{{- $ai := index (default dict .Values.statelessbackendServices) "ai" | default dict -}}
{{- $mode := ternary (toString $ai.colocateWithWiki) (toString (default "auto" $ai.colocateWithWiki)) (kindIs "bool" $ai.colocateWithWiki) -}}
{{- if and (include "bluespice.aiServiceEnabled" (list . "ai")) (not $ai.affinity) (or (eq $mode "true") (and (eq $mode "auto") .Values.wikiServicesCombineWebAndTask)) -}}true{{- end -}}
{{- end -}}

{{/*
Name and key of the Secret holding the AI database (Neo4j) password.
Use: $s := include "bluespice.aiDatabaseSecret" $ | fromYaml
*/}}
{{- define "bluespice.aiDatabaseSecret" -}}
{{- $aiDb := default dict (index (default dict .Values.statefulBackendServices) "aiDatabase") -}}
{{- $existing := default dict $aiDb.existingSecret -}}
name: {{ default "bluespice-ai-database-secrets" $existing.name }}
key: {{ default "NEO4J_PASSWORD" $existing.passwordKey }}
{{- end -}}

{{/*
Env entry for the wiki database password, named as requested. Same source
selection as the wiki containers: bundled MariaDB, chart Secret or existingSecret.
Use: include "bluespice.dbPassEnv" (list $ "AI__MYSQL__PASSWORD")
*/}}
{{- define "bluespice.dbPassEnv" -}}
{{- $root := index . 0 -}}
{{- $envName := index . 1 -}}
{{- $sbs := default dict $root.Values.statefulBackendServices -}}
{{- $statefulDbEnabled := dig "database" "enabled" false $sbs -}}
{{- $wikiEnv := default dict $root.Values.wikiEnv -}}
{{- $secretEnv := default dict $wikiEnv.secretEnv -}}
{{- $existing := default dict $wikiEnv.existingSecret -}}
{{- if $statefulDbEnabled }}
- name: {{ $envName }}
  valueFrom:
    secretKeyRef:
      name: bluespice-database-secrets
      key: MARIADB_PASSWORD
{{- else if or $secretEnv.DB_PASS $existing.name }}
- name: {{ $envName }}
  valueFrom:
    secretKeyRef:
      name: {{ default (printf "%s-wiki-secrets" (include "bluespice.fullname" $root)) $existing.name }}
      key: {{ default "DB_PASS" $existing.dbKey }}
{{- end }}
{{- end -}}

{{/*
Default env for AI services, filled in when the user leaves a key empty.
Values come from wikiEnv and the other AI services so they are set once.
Use: $defaults := include "bluespice.aiConfigDefaults" (list $ $key) | fromYaml
*/}}
{{- define "bluespice.aiConfigDefaults" -}}
{{- $root := index . 0 -}}
{{- $key := index . 1 -}}
{{- $cfg := default dict (dig "configEnv" dict (default dict $root.Values.wikiEnv)) -}}
{{- $stateless := default dict $root.Values.statelessbackendServices -}}
{{- $stateful := default dict $root.Values.statefulBackendServices -}}
{{- if eq $key "chat" }}
{{- $proto := default "http" $cfg.WIKI_PROTOCOL | toString -}}
{{- $port := default "" $cfg.WIKI_PORT | toString -}}
{{- $portSuffix := printf ":%s" $port -}}
{{- if or (eq $port "") (and (eq $proto "http") (eq $port "80")) (and (eq $proto "https") (eq $port "443")) -}}
{{- $portSuffix = "" -}}
{{- end }}
CHAT_WIKI_BASE_URL: {{ printf "http://%s" (dig "wiki-web" "name" "wiki-web" (default dict $root.Values.wikiServices)) | quote }}
CHAT_WIKI_ARTICLE_ENDPOINT: {{ printf "%s://%s%s%s%s" $proto (toString $cfg.WIKI_HOST) $portSuffix (default "/" $cfg.WIKI_BASE_PATH) (default "wiki" $cfg.WIKI_ARTICLE_PATH) | quote }}
{{- if include "bluespice.aiServiceEnabled" (list $root "ai") }}
{{- $ai := index $stateless "ai" }}
CHAT_AI_CHAT_SERVICE_URL: {{ printf "http://%s:%v" $ai.name $ai.port | quote }}
{{- end }}
{{- else if eq $key "ai" }}
AI__MYSQL__HOST: {{ toString $cfg.DB_HOST | quote }}
AI__MYSQL__USER: {{ toString $cfg.DB_USER | quote }}
AI__MYSQL__DB_NAME: {{ toString $cfg.DB_NAME | quote }}
{{- $aiDb := default dict (index $stateful "aiDatabase") }}
AI__NEO4J__URL: {{ printf "neo4j://%s:%v" (default "ai-database" $aiDb.name) (default 7687 $aiDb.port) | quote }}
{{- end }}
{{- end -}}
