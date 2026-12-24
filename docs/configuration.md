---
type: Configuration
title: krateo-auth-blueprint — configuration
description: The whole configuration surface of the three auth blueprints — every value of the basic, github, and keycloak charts, typed by each values.schema.json, plus the security invariants (no inline secrets) that hold across all of them.
resource: oci://ghcr.io/krateo-blueprints/charts
tags: [krateo, values, configuration, authn, keycloak]
timestamp: 2026-08-11T00:00:00Z
---

# Configuration

Each blueprint chart is configured by its own `chart/values.yaml`, fully typed by
`chart/values.schema.json` (`additionalProperties: false` — an unknown key fails
`helm lint`). Because the composition's generated CRD is derived from that same
schema, these values are also the `spec` shape of the CRD instance you create in
Krateo ([api](./api.md)).

## `basic` (`krateo-auth-basic`)

| key | default | effect |
|---|---|---|
| `namespace` | `krateo-system` | Namespace the rendered Users/Secrets land in — where AuthN reads basic Users. |
| `avatarURL` | `""` | Applied to every `User.spec.avatarURL` (the CRD requires the field; empty string is valid). |
| `users` | `[]` | The users to provision. Each entry renders one `User` and, unless `passwordSecretRef` is set, one `kubernetes.io/basic-auth` Secret. |
| `users[].username` | — (**required**) | Login name; also the name of the rendered `User` and Secret. |
| `users[].password` | one-of | Inline plaintext password. **Demo only** — visible in the composition spec and the rendered Secret's `stringData`. |
| `users[].passwordSecretRef` | one-of | `{name, namespace?, key?}` of an existing Secret (preferred; e.g. materialized by external-secrets). When set, no Secret is rendered for this user; `namespace` defaults to `namespace`, `key` to `password`. |
| `users[].displayName` | `username` | Human-friendly name. |
| `users[].groups` | `[]` | Krateo groups the user belongs to (bound to roles by RBAC). |

Provide **exactly one** of `password` or `passwordSecretRef` per user; omitting
both fails the render with `'password' is required when passwordSecretRef is not
set`.

## `github` (`krateo-auth-github`)

| key | default | effect |
|---|---|---|
| `clientID` | `"<YOUR_GITHUB_OAUTH_APP_CLIENT_ID>"` (**required**) | GitHub OAuth App client id (public identifier). |
| `clientSecretRef` | `{name: oauth-github-client-secret, namespace: "", key: clientSecret}` (**required**) | Reference to the Secret holding the OAuth App client secret. The secret is **never** rendered by this chart. Empty `namespace` defaults to `namespace` at render time. |
| `organization` | `"<YOUR_GITHUB_ORG>"` (**required**) | GitHub org login to gate on; only teams in this org become Krateo groups. Injected into the GraphQL query, not hardcoded. |
| `redirectURL` | `"https://<YOUR_KRATEO_HOST>/auth?kind=oauth"` (**required**) | Must exactly match the OAuth App's Authorization callback URL. |
| `namespace` | `krateo-system` | AuthN namespace the OAuthConfig/RESTAction/Secrets land in. |
| `authURL` | `https://github.com/login/oauth/authorize` | OAuth authorize endpoint (override for GitHub Enterprise Server). |
| `tokenURL` | `https://github.com/login/oauth/access_token` | OAuth token endpoint (override for GHES). |
| `scopes` | `[read:user, read:org]` | OAuth scopes; `read:org` is needed to read org/team membership for groups. |
| `apiURL` | `https://api.github.com` | GitHub REST API base (endpoint Secret `github-api`). |
| `graphqlURL` | `https://api.github.com/graphql` | GitHub GraphQL API base (endpoint Secret `github-graphql-api`). |
| `renderExampleClientSecret` | `false` | Render a **placeholder** client-secret Secret (dummy value) so the chart renders end-to-end for shape reference. Keep `false` for real installs. |

## `keycloak` (`krateo-auth-keycloak`)

The largest surface. Grouped by concern; see `blueprints/keycloak/design.md` for
semantics and the emitted CR chain.

### Org mapping and endpoint

| key | default | effect |
|---|---|---|
| `orgMapping.org` | `acme` | CMP Org this instance provisions for; stamped as the `krateo.io/org` label. |
| `orgMapping.namespace` | `krateo-system` | Namespace the emitted CRs and `OIDCConfig` land in (else the release namespace). |
| `keycloak.baseUrl` | `https://keycloak.example.com` | Keycloak base URL; the OIDC `discoveryURL` is derived as `{baseUrl}/realms/{realm}/.well-known/openid-configuration`. |
| `keycloak.configurationRef` | `{name: keycloak-admin, namespace: krateo-system}` | The pre-installed per-Kind `<Kind>Configuration` CR (admin bearer token) each KOG CR references. |

### Realm and MFA (`realm.*`)

| key | default | effect |
|---|---|---|
| `realm.name` | `acme` | The realm (immutable natural key); per Org this is the Org's realm. Referenced by every KOG CR and by the discovery URL. |
| `realm.displayName` / `.enabled` / `.loginWithEmailAllowed` / `.sslRequired` | `ACME` / `true` / `true` / `external` | Realm attributes mapped 1:1 to `KeycloakRealm.spec`. |
| `realm.mfa.policy` | `none` | Mechanism preset: `none` (no policy, no flow), `otp` (TOTP policy + `CONFIGURE_TOTP` + `auth-otp-form` step-up), `webauthn`, `webauthn-passwordless`. |
| `realm.mfa.requiredActions` | `[]` | Explicit required-action aliases; empty → derived from `policy`. |
| `realm.mfa.renderFlow` | `false` | Force the step-up flow even with `policy: none` (rare). |
| `realm.mfa.secondFactorProvider` | `""` | Override the LoA2 authenticator; empty → derived from `policy` (`otp`→`auth-otp-form`, `webauthn`→`auth-webauthn-authenticator`, …). |
| `realm.mfa.flowAlias` | `""` | Custom browser-mfa flow alias; empty → `<realm.name>-browser-mfa`. |
| `realm.mfa.loa1MaxAge` / `.loa2MaxAge` | `36000` / `0` | `loa-max-age` (seconds) for each conditional-level-of-authentication step (LoA1 valid for the session; LoA2 re-authenticates each time). |
| `realm.mfa.bindBrowserFlow` | `false` | Bind the custom flow as the realm's `browserFlow`. **Keep `false` on the first apply** so the flow converges before the realm references its alias, then flip it. |
| `realm.otpPolicy` | `{}` | Field-by-field deep-override of the OTP realm policy preset (override wins). |
| `realm.webAuthnPolicy` | `{}` | Field-by-field deep-override of the WebAuthn realm policy preset. |
| `realm.directGrantFlow` | `""` | Optional non-browser flow binding (advanced; verbatim alias). |

### Groups claim form

| key | default | effect |
|---|---|---|
| `groupsFullPath` | `false` | Form of the `groups` claim. `false` → bare group names (`admins`), today's behaviour; `true` → Keycloak's full paths (`/admins`, `/team/dev`). Rendered as `"full.path"` on every `oidc-group-membership-mapper` of every client; a mapper whose own `config` sets `"full.path"` keeps that explicit value. Set it together with the platform's full-path switch — authn's `OIDCConfig` `allowedGroups` and the Kubernetes bindings then need the matching form (this blueprint sets no `allowedGroups`). |

### Clients (`clients[]`)

The first entry is the Krateo authn relying party the `OIDCConfig` targets.

| key | default | effect |
|---|---|---|
| `clients[].clientId` | `krateo-authn` | The OIDC RP client id (the realm's `KeycloakClient` name). |
| `clients[].name` | `Krateo AuthN` | Human-friendly client name. |
| `clients[].public` | `false` | `false` → confidential client (`client-secret` authenticator). |
| `clients[].redirectUris` / `.webOrigins` | portal URLs | The client's redirect URIs and web origins. |
| `clients[].postLogoutRedirectUris` | the portal's `/login` | Where Keycloak may send the browser after a sign-out (the client attribute `post.logout.redirect.uris`). The portal sends its `/login` page; without it a sign-out ends on Keycloak's "Invalid redirect uri" page. `clients[].attributes` wins when it sets the same attribute. |
| `clients[].protocolMappers` | groups mapper | Inline `KeycloakClient` protocol mappers (e.g. `oidc-group-membership-mapper`, whose `full.path` comes from `groupsFullPath` unless its config sets it). |
| `clients[].acr.loaMap` / `.defaultAcrValues` / `.attributes` | — (optional) | ACR→LoA mapping (e.g. `{silver:1, gold:2}`), JSON-encoded into the standard `acr.loa.map` / `default.acr.values` client attributes; `attributes` is a passthrough. |

### Brokers (`brokers[]`)

Upstream IdPs federated (brokered) inside the realm. Empty by default.

| key | default | effect |
|---|---|---|
| `brokers[].alias` | — | Broker alias; the `KeycloakIdentityProvider` name and the parent of its mappers. |
| `brokers[].providerId` | — | `github` \| `oidc` \| `keycloak-oidc` \| `saml`. |
| `brokers[].enabled` / `.config` | — | Provider enablement and the provider config passthrough (e.g. `clientId`). The upstream **client secret is delivered to Keycloak out-of-band, never inlined here.** |
| `brokers[].mappers[]` | `[]` | `KeycloakIdentityProviderMapper`s (e.g. `hardcoded-group-idp-mapper`), one per entry, parented to the broker alias. |

### authn OIDCConfig (`authn.*`)

| key | default | effect |
|---|---|---|
| `authn.oidcConfigName` | `keycloak-oidc` | Name of the emitted `OIDCConfig`. |
| `authn.redirectURI` | `https://portal.example.com/auth?kind=oidc` | AuthN callback (the Krateo frontend requires the `/auth?kind=oidc` shape). |
| `authn.additionalScopes` | `groups` | Extra OIDC scopes (e.g. `groups` for the group-membership claim). |
| `authn.clientID` | `""` | RP client id; empty → the first `clients[]` entry's `clientId`. |
| `authn.clientSecretRef` | `{name: keycloak-oidc-secret, namespace: krateo-system, key: clientSecret}` | Secret holding the realm RP client secret. **Never inline a secret.** |
| `authn.graphics` | key icon | Optional login-button graphics (`icon`, `displayName`, `backgroundColor`, `textColor`). |

## Security invariants (all three blueprints)

- **No real secrets in this repo.** Basic-auth passwords, the GitHub OAuth App
  client secret, upstream broker client secrets, and the Keycloak RP client secret
  are all provided out-of-band — preferably materialized by external-secrets — and
  referenced by a Secret selector, never inlined.
- **The demo/placeholder paths are opt-in and dummy.** The `basic` inline
  `password` and the `github` `renderExampleClientSecret` Secret are demo-only; the
  placeholder value is never a real secret.
- **Charts are hook-free and deterministic** so they converge under the Krateo
  composition-dynamic-controller and never drive reconcile churn
  ([release](./release.md)).
