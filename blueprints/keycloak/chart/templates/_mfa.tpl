{{/*
MFA / authentication-flow helpers. The CRs these render — KeycloakRequiredAction,
KeycloakAuthenticationFlow, KeycloakAuthenticationExecution — all exist on KOG
main (merged: PR #3 flows/required-actions/realm-policy, PR #5 executions). The
rendered output lives in keycloakmfa.yaml; this file holds the derivations.

Design: the flow is Keycloak's canonical step-up ladder, mechanism-only —
  <realm>-browser-mfa
    ├── auth-cookie                     ALTERNATIVE
    ├── identity-provider-redirector    ALTERNATIVE   (present iff brokers exist)
    └── <flow>-forms         (subflow)  ALTERNATIVE
        ├── <flow>-loa1      (subflow)  CONDITIONAL   → acr 1 (password)
        │   ├── conditional-level-of-authentication  REQUIRED  loa 1
        │   └── auth-username-password-form          REQUIRED
        └── <flow>-loa2      (subflow)  CONDITIONAL   → acr 2 (second factor)
            ├── conditional-level-of-authentication  REQUIRED  loa 2
            └── <secondFactorProvider>                REQUIRED
The second-factor provider is chosen from mfa.policy (otp -> auth-otp-form,
webauthn -> auth-webauthn-authenticator, passwordless -> auth-webauthn-passwordless-authenticator);
override with mfa.secondFactorProvider.
*/}}

{{/*
Second-factor authenticator provider id for the LoA2 leg, derived from mfa.policy.
Overridable via realm.mfa.secondFactorProvider.
*/}}
{{- define "authkc.secondFactorProvider" -}}
{{- $mfa := .Values.realm.mfa | default dict -}}
{{- if $mfa.secondFactorProvider -}}
{{- $mfa.secondFactorProvider -}}
{{- else -}}
{{- $policy := $mfa.policy | default "none" -}}
{{- if eq $policy "otp" -}}auth-otp-form
{{- else if eq $policy "webauthn" -}}auth-webauthn-authenticator
{{- else if eq $policy "webauthn-passwordless" -}}auth-webauthn-passwordless-authenticator
{{- else -}}auth-otp-form
{{- end -}}
{{- end -}}
{{- end -}}

{{/*
Default required actions for a given mfa.policy, when realm.mfa.requiredActions is
unset. otp -> CONFIGURE_TOTP; webauthn* -> webauthn-register. Returns a JSON list
string (consumed via fromJsonArray at the call site).
*/}}
{{- define "authkc.defaultRequiredActions" -}}
{{- $policy := (.Values.realm.mfa | default dict).policy | default "none" -}}
{{- if eq $policy "otp" -}}["CONFIGURE_TOTP"]
{{- else if eq $policy "webauthn" -}}["webauthn-register"]
{{- else if eq $policy "webauthn-passwordless" -}}["webauthn-register-passwordless"]
{{- else -}}[]
{{- end -}}
{{- end -}}

{{/*
Human name + providerId for a required-action alias. Keycloak's built-in actions
key on a fixed providerId == alias; name is cosmetic. Returns "providerId|name".
*/}}
{{- define "authkc.requiredActionMeta" -}}
{{- $alias := . -}}
{{- if eq $alias "CONFIGURE_TOTP" -}}CONFIGURE_TOTP|Configure OTP
{{- else if eq $alias "webauthn-register" -}}webauthn-register|Webauthn Register
{{- else if eq $alias "webauthn-register-passwordless" -}}webauthn-register-passwordless|Webauthn Register Passwordless
{{- else -}}{{ $alias }}|{{ $alias }}
{{- end -}}
{{- end -}}
