{{/*
Target namespace for emitted CRs: the Org's namespace when set, else Release namespace.
*/}}
{{- define "authkc.namespace" -}}
{{- if and .Values.orgMapping .Values.orgMapping.namespace -}}
{{- .Values.orgMapping.namespace -}}
{{- else -}}
{{- .Release.Namespace -}}
{{- end -}}
{{- end -}}

{{/*
Common labels stamped on every emitted CR (provenance / selectability).
*/}}
{{- define "authkc.labels" -}}
app.kubernetes.io/managed-by: {{ .Release.Service }}
app.kubernetes.io/part-of: krateo-auth-keycloak
{{- with .Values.orgMapping }}{{ with .org }}
krateo.io/org: {{ . | quote }}
{{- end }}{{ end }}
krateo.io/realm: {{ .Values.realm.name | quote }}
{{- end -}}

{{/*
Realm RP clientId used by the authn OIDCConfig: explicit authn.clientID, else the
first clients[] entry.
*/}}
{{- define "authkc.rpClientId" -}}
{{- if .Values.authn.clientID -}}
{{- .Values.authn.clientID -}}
{{- else -}}
{{- (index .Values.clients 0).clientId -}}
{{- end -}}
{{- end -}}

{{/*
OIDC discovery URL derived from the Keycloak base URL + realm name.
*/}}
{{- define "authkc.discoveryURL" -}}
{{- printf "%s/realms/%s/.well-known/openid-configuration" (trimSuffix "/" .Values.keycloak.baseUrl) .Values.realm.name -}}
{{- end -}}

{{/*
Reference to the pre-installed <Kind>Configuration CR (bearer admin token).
*/}}
{{- define "authkc.configurationRef" -}}
name: {{ .Values.keycloak.configurationRef.name }}
namespace: {{ .Values.keycloak.configurationRef.namespace }}
{{- end -}}

{{/*
Canonical alias of the custom browser MFA flow. Overridable via realm.mfa.flowAlias.
*/}}
{{- define "authkc.mfaFlowAlias" -}}
{{- .Values.realm.mfa.flowAlias | default (printf "%s-browser-mfa" .Values.realm.name) -}}
{{- end -}}

{{/*
Whether the MFA authentication-flow / executions surface should be rendered.
True when realm.mfa.policy requests a second factor (otp / webauthn*) OR the
flow is explicitly force-enabled. policy=none => no flow rendered.
*/}}
{{- define "authkc.mfaFlowEnabled" -}}
{{- $mfa := .Values.realm.mfa | default dict -}}
{{- $policy := $mfa.policy | default "none" -}}
{{- if or (ne $policy "none") ($mfa.renderFlow | default false) -}}
true
{{- end -}}
{{- end -}}

{{/*
OTP (TOTP) realm policy block. Rendered when policy=otp, or realm.otpPolicy is
set explicitly. Returns YAML (a map merged into KeycloakRealm.spec) or empty.
The preset is a MECHANISM default; realm.otpPolicy deep-overrides field-by-field.
*/}}
{{- define "authkc.otpPolicy" -}}
{{- $policy := (.Values.realm.mfa | default dict).policy | default "none" -}}
{{- $preset := dict -}}
{{- if eq $policy "otp" -}}
{{- $preset = dict
    "otpPolicyType" "totp"
    "otpPolicyAlgorithm" "HmacSHA1"
    "otpPolicyDigits" 6
    "otpPolicyPeriod" 30
    "otpPolicyLookAheadWindow" 1
    "otpPolicyCodeReusable" false -}}
{{- end -}}
{{- $override := .Values.realm.otpPolicy | default dict -}}
{{- $merged := mergeOverwrite (deepCopy $preset) $override -}}
{{- if $merged -}}
{{- toYaml $merged -}}
{{- end -}}
{{- end -}}

{{/*
WebAuthn realm policy block. Rendered when policy=webauthn/webauthn-passwordless,
or realm.webAuthnPolicy is set explicitly. realm.webAuthnPolicy deep-overrides.
*/}}
{{- define "authkc.webAuthnPolicy" -}}
{{- $policy := (.Values.realm.mfa | default dict).policy | default "none" -}}
{{- $preset := dict -}}
{{- if or (eq $policy "webauthn") (eq $policy "webauthn-passwordless") -}}
{{- $preset = dict
    "webAuthnPolicyRpEntityName" (.Values.realm.displayName | default .Values.realm.name)
    "webAuthnPolicySignatureAlgorithms" (list "ES256" "RS256")
    "webAuthnPolicyAttestationConveyancePreference" "none"
    "webAuthnPolicyRequireResidentKey" "not specified"
    "webAuthnPolicyUserVerificationRequirement" "preferred" -}}
{{- end -}}
{{- $override := .Values.realm.webAuthnPolicy | default dict -}}
{{- $merged := mergeOverwrite (deepCopy $preset) $override -}}
{{- if $merged -}}
{{- toYaml $merged -}}
{{- end -}}
{{- end -}}
