{{/*
Namespace where AuthN reads the OAuthConfig/RESTAction; default krateo-system.
*/}}
{{- define "krateo-auth-github.namespace" -}}
{{- default "krateo-system" .Values.namespace -}}
{{- end -}}

{{/*
Namespace for the client-secret Secret reference; falls back to the AuthN ns.
*/}}
{{- define "krateo-auth-github.clientSecretNamespace" -}}
{{- $ns := include "krateo-auth-github.namespace" . -}}
{{- default $ns .Values.clientSecretRef.namespace -}}
{{- end -}}
