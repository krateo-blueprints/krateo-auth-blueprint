---
type: API
title: krateo-auth-blueprint — API
description: The contract these blueprints expose and consume — the core.krateo.io CompositionDefinition CRD each blueprint is registered as, the derived per-chart CRD, and the Krateo AuthN CRDs (User, OAuthConfig, RESTAction, OIDCConfig) and keycloak KOG CRs each blueprint renders.
resource: oci://ghcr.io/krateo-blueprints/charts
tags: [krateo, crd, compositiondefinition, authn, api]
timestamp: 2026-08-11T00:00:00Z
---

# API

A blueprint has two API surfaces: the **`CompositionDefinition`** you apply to
register it (and the CRD Krateo derives from it), and the **AuthN CRs** its chart
renders once instantiated.

## The `CompositionDefinition` CRD

Each blueprint ships one `core.krateo.io/v1alpha1 CompositionDefinition`
(`blueprints/<name>/compositiondefinition.yaml`) — the Krateo object that
registers the chart:

```yaml
apiVersion: core.krateo.io/v1alpha1
kind: CompositionDefinition
metadata:
  name: krateo-auth-basic
  namespace: krateo-system
spec:
  chart:
    url: oci://ghcr.io/krateo-blueprints/charts/krateo-auth-basic
    version: "0.1.0"
```

| field | meaning |
|---|---|
| `spec.chart.url` | the published OCI Helm chart (`oci://ghcr.io/krateo-blueprints/charts/<chart-name>`) |
| `spec.chart.version` | the exact chart version to install — must be a version that exists in GHCR ([release](./release.md)) |

The three registrations in this repo:

| Blueprint | name / chart | generated Kind |
|---|---|---|
| `basic` | `krateo-auth-basic` | `KrateoAuthBasic` |
| `github` | `krateo-auth-github` | `KrateoAuthGithub` |
| `keycloak` | `krateo-auth-keycloak` | `KrateoAuthKeycloak` |

### The derived per-chart CRD

When Krateo's core-provider installs a `CompositionDefinition`, it generates a CRD
whose **Kind** is the chart name CamelCased (dashes dropped: `krateo-auth-github`
→ `KrateoAuthGithub`) and whose **spec schema** is derived from the chart's
`values.schema.json`. Creating an instance of that Kind — with a spec matching the
values documented in [configuration](./configuration.md) — is what drives the
composition-dynamic-controller to render and reconcile the AuthN CRs below. Because
the CRD is derived from `values.schema.json`, every value must be scalar-typed and
the schema uses `additionalProperties: false`.

## AuthN CRs each blueprint renders

The rendered objects are the real contract with the Krateo AuthN service. They are
consumed by AuthN (and, for the RESTAction, by Snowplow), not by this repo.

### `basic` renders

| CR | apiVersion / kind | role |
|---|---|---|
| User | `basic.authn.krateo.io/v1alpha1 User` | one per `users[]`; `spec.displayName`, `spec.avatarURL`, `spec.groups`, `spec.passwordRef` (`{name, namespace, key}`). AuthN validates the credential against the Secret at `passwordRef`. |
| Secret | `v1 Secret` (`kubernetes.io/basic-auth`) | `<username>-basic-auth`, `stringData.username`/`.password`; rendered **only** when the user has no `passwordSecretRef`. |

### `github` renders

| CR | apiVersion / kind | role |
|---|---|---|
| OAuthConfig | `oauth.authn.krateo.io/v1alpha1 OAuthConfig` (`github`) | `spec`: `clientID`, `clientSecretRef`, `authURL`, `tokenURL`, `redirectURL`, `scopes[]`, `restActionRef → github-groups`, and login-button `graphics` (`displayName`, `icon`, `backgroundColor`, `textColor` — all four required by the CRD). |
| RESTAction | `templates.krateo.io/v1 RESTAction` (`github-groups`) | `spec.api[]` with a `GET /user` step (`userInfo`) and a dependent GraphQL `POST` step (`groups`) against `organization(login:"<org>")`; each step has a `path`, an `endpointRef`, and a jq `filter`; the top-level `filter` returns `{name, email, preferredUsername, avatarURL, groups}` to AuthN. |
| Secret ×2 | `v1 Secret` (`github-api`, `github-graphql-api`) | endpoint Secrets holding the REST/GraphQL base URLs (`stringData.server-url`) the RESTAction's `endpointRef`s point at. |
| Secret (optional) | `v1 Secret` (`Opaque`) | placeholder client-secret Secret with a **dummy** value; rendered only when `renderExampleClientSecret=true`. |

The RESTAction is a Snowplow template: `spec.api[]` entries always carry a `path`;
the `groups` step declares `dependsOn: {name: userInfo}` so Snowplow's
topological sort runs identity before groups.

### `keycloak` renders

The realm/client/broker/flow CRs are keycloak KOG CRs (API group
`keycloak.ogen.krateo.io/v1alpha1`); the terminal `OIDCConfig` is an AuthN CR.

| CR | apiVersion / kind | when |
|---|---|---|
| KeycloakRealm | `keycloak.ogen.krateo.io/v1alpha1 KeycloakRealm` | always; attrs + (with a non-`none` policy) OTP/WebAuthn policy fields + (with `bindBrowserFlow`) the `browserFlow` binding. |
| KeycloakClient | `…/v1alpha1 KeycloakClient` | one per `clients[]`; inline `protocolMappers`, optional ACR→LoA attributes. |
| KeycloakIdentityProvider | `…/v1alpha1 KeycloakIdentityProvider` | one per `brokers[]`. |
| KeycloakIdentityProviderMapper | `…/v1alpha1 KeycloakIdentityProviderMapper` | one per `brokers[].mappers[]`, parented to the broker alias. |
| KeycloakRequiredAction | `…/v1alpha1 KeycloakRequiredAction` | MFA only (`policy != none` or `renderFlow`). |
| KeycloakAuthenticationFlow | `…/v1alpha1 KeycloakAuthenticationFlow` | MFA only; the `<realm>-browser-mfa` container. |
| KeycloakAuthenticationExecution | `…/v1alpha1 KeycloakAuthenticationExecution` | MFA only; the step-up ladder (LoA1 password → LoA2 second factor). |
| OIDCConfig | `oidc.authn.krateo.io/v1alpha1 OIDCConfig` | always; `discoveryURL` derived from `keycloak.baseUrl` + realm, `redirectURI`, `clientID`, `clientSecret` (`{name, namespace, key}`), optional `additionalScopes` and `graphics`. |

Rendered counts for reference: the `values-basic.yaml` sample emits 3 documents
(realm + client + `OIDCConfig`); the `values-mfa-otp.yaml` sample emits 17 (realm,
2 clients, 1 broker + 1 mapper, 1 required action, 1 flow, 9 executions, 1
`OIDCConfig`). Ordering and the CR dependency chain are specified in
`blueprints/keycloak/design.md`.

## Dependencies assumed present

- **AuthN** must be installed, and the charts must be installed in the namespace it runs in: it reads
  Users, `OAuthConfig` and `OIDCConfig` only from there. The charts create all objects in the release's namespace.
- **Snowplow** reconciles the `github` RESTAction and the KOG's delegated actions.
- **The keycloak KOG** and the per-Kind `<Kind>Configuration` CRs (admin bearer
  token) must be present before the `keycloak` blueprint's KOG CRs reconcile; the
  blueprint references them by name (`configurationRef`).
