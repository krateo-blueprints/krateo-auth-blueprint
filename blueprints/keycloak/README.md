# Auth blueprint: `keycloak` (Family 2, Keycloak-brokered)

**Status: COMPLETE (chart renders the full surface).** This blueprint composes the
[keycloak KOG](https://github.com/krateo-blueprints/krateo-keycloak-operator-kog). The KOG
CRs it depends on — realm (+ OTP/WebAuthn policy + flow bindings), clients (+ inline
mappers + ACR/LoA), identity-provider brokers (+ mappers), required actions,
authentication flow, and the step-up executions — are all merged on KOG `main`
(chart `0.3.0`; KOG PRs #3 + #5). `helm lint` + `helm template` are clean.

All objects are created in the release's namespace. AuthN reads the `OIDCConfig` only from the namespace it
runs in (usually `krateo-system`), so install the chart there.

**Ordering this chart decides who can sign in and with which groups. Give the right to order it only to
platform administrators.**

## What this is

Family-2 auth provisioning: **Keycloak is the IdP**, provisioned *as code* via the
keycloak KOG (a realm + client(s) + optional upstream IdP brokers + MFA/flows), and
the Krateo authn service points at it with **one** `oidc.authn.krateo.io/OIDCConfig`
targeting the realm. This is the **CMP default for Orgs** (each Org -> its own realm).

Read `design.md` for the full spec: inputs, the emitted CR chain, dependency
ordering, the Org-to-realm mapping, and the direct-vs-brokered contrast with the
Family-1 `github` blueprint.

## What renders

| Piece | Renders | KOG CR | Notes |
|---|---|---|---|
| authn `OIDCConfig` -> realm | Yes | `oidc.authn.krateo.io/v1alpha1 OIDCConfig` | discovery URL derived from `keycloak.baseUrl` + realm |
| `KeycloakRealm` (attrs + OTP/WebAuthn policy + flow bind) | Yes | `KeycloakRealm` | policy block from `realm.mfa.policy`, field-overridable |
| `KeycloakClient` (+ inline mappers + ACR/LoA) | Yes | `KeycloakClient` | `acr.loaMap`/`defaultAcrValues` -> `acr.loa.map`/`default.acr.values` |
| `KeycloakIdentityProvider` brokers | Yes | `KeycloakIdentityProvider` | one per `brokers[]` |
| `KeycloakIdentityProviderMapper` | Yes | `KeycloakIdentityProviderMapper` | one per `brokers[].mappers[]`, parent = broker alias |
| `KeycloakRequiredAction` | Yes | `KeycloakRequiredAction` | from `realm.mfa` (derived or explicit) |
| `KeycloakAuthenticationFlow` | Yes | `KeycloakAuthenticationFlow` | the `<realm>-browser-mfa` step-up container |
| `KeycloakAuthenticationExecution` (step-up ladder) | Yes | `KeycloakAuthenticationExecution` | LoA1 password -> LoA2 second factor |

The MFA surface (required actions / flow / executions / realm policy) renders **only
when `realm.mfa.policy != none`** (or `realm.mfa.renderFlow: true`). With
`policy: none` the chart emits just realm + client(s) + brokers + `OIDCConfig`.

## The step-up ladder (mechanism-only, mirrors the KOG canonical sample)

```
<realm>-browser-mfa
  ├── auth-cookie                     ALTERNATIVE  (prio 10)
  ├── identity-provider-redirector    ALTERNATIVE  (prio 20)  [iff brokers[] set]
  └── <realm>-browser-mfa-forms       ALTERNATIVE  (prio 30)  (subflow)
      ├── <realm>-browser-mfa-loa1    CONDITIONAL  (prio 10)  → acr 1 (password)
      │   ├── conditional-level-of-authentication  REQUIRED  loa 1, max-age 36000
      │   └── auth-username-password-form          REQUIRED
      └── <realm>-browser-mfa-loa2    CONDITIONAL  (prio 20)  → acr 2 (2nd factor)
          ├── conditional-level-of-authentication  REQUIRED  loa 2, max-age 0
          └── <secondFactorProvider>               REQUIRED
```

`secondFactorProvider` is chosen from `realm.mfa.policy` (`otp` -> `auth-otp-form`,
`webauthn` -> `auth-webauthn-authenticator`, `webauthn-passwordless` ->
`auth-webauthn-passwordless-authenticator`); override with
`realm.mfa.secondFactorProvider`. With a client's `acr.loaMap` (`{silver:1,gold:2}`),
an `acr_values=gold` login forces the LoA2 leg and the issued token carries `acr=2`.

**Ordering safety:** the realm's `browserFlow` binding is emitted **only** when
`realm.mfa.bindBrowserFlow: true`. Keep it `false` on the first apply (the flow must
converge before the realm can reference its alias), then flip it on a later apply —
mirrors the KOG sample's create-order note.

## Layout

```
blueprints/keycloak/
  design.md                     # the Family-2 spec (read this first)
  compositiondefinition.yaml    # Krateo CompositionDefinition -> the chart
  README.md                     # this file
  samples/
    values-basic.yaml           # realm + client + OIDCConfig (policy=none)
    values-mfa-otp.yaml         # + OTP step-up ladder + ACR client + GitHub broker
  chart/
    Chart.yaml
    values.yaml                 # example inputs (documented)
    values.schema.json          # validated input shape
    templates/
      _helpers.tpl              # namespace, labels, discovery URL, policy presets
      _mfa.tpl                  # MFA derivations (second factor, required actions)
      oidcconfig.yaml           # authn OIDCConfig — complete
      keycloakrealm.yaml        # KeycloakRealm (attrs + policy + flow bind)
      keycloakclients.yaml      # KeycloakClient per clients[] (+ ACR/LoA)
      keycloakbrokers.yaml      # KeycloakIdentityProvider(+mapper) per brokers[]
      keycloakmfa.yaml          # required actions + flow + execution ladder
```

## Usage

```sh
helm lint  blueprints/keycloak/chart
helm template acme blueprints/keycloak/chart                                   # policy=none
helm template acme blueprints/keycloak/chart -f blueprints/keycloak/samples/values-mfa-otp.yaml
```

Prerequisites (out of scope for the chart): the keycloak KOG installed, the per-Kind
`<Kind>Configuration` CRs present (admin bearer token via ESO), and a Secret holding
the realm RP client secret referenced by `authn.clientSecretRef`.

## Notes

- `groupsFullPath` (default `false`) sets `"full.path"` on every
  `oidc-group-membership-mapper`: bare group names (`admins`) vs. full paths
  (`/admins`). A mapper whose own `config` sets `"full.path"` keeps it.
- No real secrets: client secrets are referenced via a `Secret` selector, never inline.
  Broker (upstream) client secrets are delivered to Keycloak out-of-band, never rendered.
- Mechanism-only + overridable: `realm.mfa.policy` is a preset; `realm.otpPolicy` /
  `realm.webAuthnPolicy` deep-override the preset field-by-field.
- Placeholders only (`example.com`, generic `acme`/`krateo` names).
