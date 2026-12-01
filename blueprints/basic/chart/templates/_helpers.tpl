{{/*
Namespace where AuthN reads Users; defaults to krateo-system.
*/}}
{{- define "krateo-auth-basic.namespace" -}}
{{- default "krateo-system" .Values.namespace -}}
{{- end -}}

{{/*
Validate a single user entry: username required, and exactly one of
(password | passwordSecretRef) must be provided.
Call with the user dict as the context.
*/}}
{{- define "krateo-auth-basic.validateUser" -}}
{{- if not .username -}}
{{- fail "each users[] entry requires a non-empty 'username'" -}}
{{- end -}}
{{- $hasInline := hasKey . "password" -}}
{{- $hasRef := hasKey . "passwordSecretRef" -}}
{{- if and $hasInline $hasRef -}}
{{- fail (printf "user %q: set either 'password' or 'passwordSecretRef', not both" .username) -}}
{{- end -}}
{{- if and (not $hasInline) (not $hasRef) -}}
{{- fail (printf "user %q: one of 'password' or 'passwordSecretRef' is required" .username) -}}
{{- end -}}
{{- end -}}
