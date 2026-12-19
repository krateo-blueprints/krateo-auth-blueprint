# Family-2 (Keycloak-brokered) auth-provisioning blueprint — DESIGN SPEC

> **Family 2**. Status: **COMPLETE (chart renders the full surface).**
> This blueprint composes the
> [keycloak KOG](https://github.com/krateo-blueprints/krateo-keycloak-operator-kog); every KOG
> CR it depends on is merged on KOG `main` (chart `0.3.0`; PRs #3 + #5 — the latter
> re-landed the auto-closed #4). Sections previously marked *pending KOG* now render.
> `helm lint` + `helm template` are clean; `helm template` output parses as valid YAML.

## 1. Concept

In Family 2, **Keycloak is the IdP**, and it is provisioned **as code** through the
keycloak KOG. A single blueprint composition emits, in dependency order:

1. a **realm** (`KeycloakRealm`),
2. one or more **clients** (`KeycloakClient`) — at minimum the Krateo authn RP,
3. optional **upstream IdP brokers** (`KeycloakIdentityProvider` + `KeycloakIdentityProviderMapper`) —
   GitHub / SAML / LDAP-style providers *federated inside* Keycloak,
4. optional **MFA / authentication flows** (`KeycloakAuthenticationFlow`,
   `KeycloakAuthenticationExecution`, `KeycloakRequiredAction`, realm OTP/WebAuthn
   policy) — **merged (KOG PR #3 + #5); rendered from `realm.mfa`**,
5. exactly **one** authn `oidc.authn.krateo.io/OIDCConfig` pointing at that realm.

The Krateo apiserver / authn then does OIDC against **the Keycloak realm only** —
never directly against GitHub/LDAP/etc. Keycloak brokers those.

This is the **CMP default for Orgs**: each Org gets its own Keycloak realm, and that
Org's apiserver OIDC points at that Org's realm. The blueprint is instantiated
once per Org (**Org -> realm** mapping, see section 5).

### 1.1 Direct vs. brokered — contrast with the `github` (Family 1) blueprint

| | Family 1 `github` blueprint | Family 2 `keycloak` blueprint (this one) |
|---|---|---|
| Who is the IdP authn talks to | GitHub **directly** | **Keycloak realm** |
| Upstream provider (e.g. GitHub) | *is* the OIDC/OAuth IdP | is **brokered** — a `KeycloakIdentityProvider` federated inside the realm |
| CRs emitted | authn `GitHubConfig` (direct) | realm + client(s) + brokers + flows + authn `OIDCConfig`->realm |
| MFA / step-up / required actions | whatever the upstream offers | **owned in Keycloak** as code (flows/executions) |
| Add a second upstream | new authn config | new `KeycloakIdentityProvider`, same single `OIDCConfig` unchanged |
| CMP fit | small / single-provider setups | **default for Orgs** (one realm per Org, uniform MFA/policy) |

The load-bearing difference: **"same upstream provider, direct vs brokered."** GitHub
can appear in *both* families — in Family 1 authn points *at GitHub*; in Family 2
GitHub becomes a `KeycloakIdentityProvider` broker inside the realm and authn points
*at Keycloak*. Family 2 buys uniform, as-code MFA/authz policy across every upstream at
the cost of running Keycloak.

## 2. Inputs (see `chart/values.schema.json`)

| Input | Shape | Notes |
|---|---|---|
| `realm.name` | string (immutable natural key) | the realm; per-Org this is the Org's realm name |
| `realm.displayName`, `realm.enabled`, `realm.loginWithEmailAllowed`, `realm.sslRequired` | realm attrs | map 1:1 to `KeycloakRealm.spec` |
| `realm.mfa` | `{ policy: none|otp|webauthn|webauthn-passwordless, requiredActions[] }` | **pending KOG PRs #3/#4** |
| `clients[]` | `[{ clientId, name, redirectUris[], webOrigins[], public }]` | at least the authn RP |
| `brokers[]` | `[{ alias, providerId: github|oidc|saml|keycloak-oidc, config{}, mappers[] }]` | upstream IdPs federated in Keycloak |
| `authn.oidcConfigName` | string | name of the emitted `OIDCConfig` |
| `authn.redirectURI` | string | authn callback (Krateo frontend requires `/auth?kind=oidc`) |
| `groupsFullPath` | bool (default false) | `groups` claim form: bare names vs. full paths (`full.path` on `oidc-group-membership-mapper`; an explicit per-mapper value wins) |
| `authn.additionalScopes` | string | e.g. `groups` for the group-membership mapper claim |
| `authn.clientSecretRef` | `{ name, namespace, key }` | Secret holding the realm RP client secret (**never inline**) |
| `keycloak.baseUrl` | string | used to derive `discoveryURL` = `{baseUrl}/realms/{realm}/.well-known/openid-configuration` |
| `orgMapping` | `{ org, namespace }` | CMP Org -> realm/namespace binding (see section 5) |

## 3. Emitted CR chain and dependency ordering

```
                 (per Org instantiation)
KeycloakRealm  (realm = <org-realm>)                         [KOG: exists today]
   |  (realm natural key referenced by everything below)
   |-> KeycloakClient  (clientId = krateo-authn RP)          [KOG: exists today]
   |       |- inline protocolMappers (e.g. groups)           [KOG: exists today]
   |-> KeycloakClient  (additional RPs, optional)            [KOG: exists today]
   |-> KeycloakIdentityProvider (broker: github/saml/...)    [KOG: exists today]
   |       |-> KeycloakIdentityProviderMapper (claims->roles)[KOG: exists today]
   |-> KeycloakAuthenticationFlow (MFA/step-up container)    [KOG: PENDING PR #3]
   |       |-> KeycloakAuthenticationExecution (steps)       [KOG: PENDING PR #4]
   |-> KeycloakRequiredAction (CONFIGURE_TOTP, webauthn-...) [KOG: PENDING PR #3]
   |-> (realm OTP/WebAuthn policy fields on KeycloakRealm)   [KOG: PENDING PR #3]

authn OIDCConfig (oidc.authn.krateo.io/v1alpha1)             [authn: exists today]
   discoveryURL -> {keycloak.baseUrl}/realms/{realm}/.well-known/openid-configuration
   clientID     -> the krateo-authn KeycloakClient.clientId
   clientSecret -> authn.clientSecretRef  (Secret, out-of-band)
```

**Ordering (must reconcile in this sequence):**

1. **Realm first** — every other Keycloak CR carries `spec.realm: <name>` as a
   parent natural key; the realm must exist before clients/brokers/flows reconcile.
2. **Clients & brokers** depend only on the realm (siblings, no ordering between them).
   IdP **mappers** depend on their parent `KeycloakIdentityProvider` (`alias`).
3. **Flows -> executions**: a `KeycloakAuthenticationExecution` points at its
   `flowAlias`; the `KeycloakAuthenticationFlow` must exist first. **(Pending.)**
4. **`OIDCConfig` last** — it only becomes *usable* once the realm's discovery
   endpoint is live and the RP client + its client-secret Secret exist. The
   `OIDCConfig` CR itself has no hard CR dependency on the KOG CRs (it references the
   realm by URL + `clientID` string), but it is functionally the terminal node.

Every KOG CR also references a `<Kind>Configuration` (the bearer-token config, see
KOG `samples/00-configurations.yaml`) — assumed pre-installed in the target
namespace; the blueprint references it by name (`configurationRef`).

## 4. KOG CR readiness — all merged

Source: `krateo-blueprints/krateo-keycloak-operator-kog` — `chart/assets/*` RestDefinitions,
`samples/`, merged PRs. API group **`keycloak.ogen.krateo.io/v1alpha1`**.

**On `main` (chart `0.3.0`):**
- `KeycloakRealm` (+ OTP/WebAuthn policy fields `otpPolicy*`/`webAuthnPolicy*`,
  flow bindings `browserFlow`/`directGrantFlow`), `KeycloakClient` (inline
  `protocolMappers`; ACR->LoA via `attributes.acr.loa.map`/`default.acr.values`),
  `KeycloakProtocolMapper`, `KeycloakClientScope`, `KeycloakGroup`,
  `KeycloakIdentityProvider`, `KeycloakIdentityProviderMapper`
- `KeycloakRequiredAction` (alias-keyed: `CONFIGURE_TOTP`, `webauthn-register`, ...)
- `KeycloakAuthenticationFlow` (top-level flow container)
- `KeycloakAuthenticationExecution` (executions/subflows *inside* a flow, via
  delegated Snowplow `RESTActions`; assembles the canonical step-up ladder
  LoA1 password -> LoA2 second-factor, `acr=2` tokens)
- per-kind `<Kind>Configuration` CRs (bearer-token auth block)

Provenance of the flows/MFA surface: **KOG PR #3** (`feat/auth-flows-mfa-acr-crs`,
merged) landed the realm policy fields, `KeycloakRequiredAction`,
`KeycloakAuthenticationFlow` and client ACR->LoA; **KOG PR #4** was auto-closed when
its stacked base merged, and **re-landed identically as KOG PR #5**
(`feat/c1-authentication-executions`, merged) which added
`KeycloakAuthenticationExecution`. Both are on `main`.

So the blueprint expresses the **entire** Family-2 surface today: realm + policy +
clients (+ ACR) + brokers (+ mappers) + required-actions + flow + step-up executions
+ the authn `OIDCConfig`. The `OIDCConfig` (authn side) has always existed.

## 5. Org -> realm mapping

- **Multi-tenant Orgs:** the blueprint is instantiated **once per Org**.
  `orgMapping.org` selects the Org; `realm.name` is that Org's realm;
  `orgMapping.namespace` is where the Org's CRs + `OIDCConfig` land. Each Org's
  apiserver OIDC -> that Org's realm — realms are the tenant isolation boundary.
- **As-code / GitOps-native:** every identity artifact (realm, clients, brokers,
  MFA flows) is a Kubernetes CR reconciled by the KOG against Keycloak's Admin API —
  no click-ops. This is the **GitOps-Native-Keycloak** path: the realm's *entire*
  auth surface (including step-up/MFA via PR #3/#4) is declarative and diff-able.
- **Uniform policy across upstreams:** because upstreams are **brokered**
  (`KeycloakIdentityProvider`) rather than talked-to directly, one realm-level
  MFA/authz/flow policy applies uniformly regardless of which upstream a user came
  from. Adding/removing an upstream is a broker CR change; the `OIDCConfig` and the
  apiserver wiring never change.

### GitOps-Native-Keycloak path

realm-as-code -> clients-as-code -> brokers-as-code -> flows/MFA-as-code ->
one `OIDCConfig`. The blueprint is the composition that renders that whole chain
from the section-2 inputs; the KOG reconciles it against a live Keycloak; ESO rotates
the admin bearer token (out of scope here, referenced by `configurationRef`).

## 6. Chart scope (what renders)

`chart/templates/` renders, from the section-2 inputs:
- `oidcconfig.yaml` — the authn `OIDCConfig` (matches the real CRD),
- `keycloakrealm.yaml` — `KeycloakRealm` (attrs + OTP/WebAuthn policy from
  `realm.mfa.policy`, overridable via `realm.otpPolicy`/`realm.webAuthnPolicy`;
  `browserFlow` bound only when `realm.mfa.bindBrowserFlow`),
- `keycloakclients.yaml` — `KeycloakClient` per `clients[]` (inline mappers + ACR/LoA),
- `keycloakbrokers.yaml` — `KeycloakIdentityProvider` (+ `KeycloakIdentityProviderMapper`)
  per `brokers[]`,
- `keycloakmfa.yaml` — `KeycloakRequiredAction`s + `KeycloakAuthenticationFlow` +
  the `KeycloakAuthenticationExecution` step-up ladder (rendered only when
  `realm.mfa.policy != none` or `realm.mfa.renderFlow`),
- `_helpers.tpl` / `_mfa.tpl` — namespace/labels/discovery-URL, the OTP/WebAuthn
  policy presets, and the MFA derivations (second-factor provider, required actions).

Validation (static): `helm lint` clean; `helm template` renders and every emitted
document parses as valid YAML; the default (`policy: none`) emits realm + client +
`OIDCConfig`; the OTP sample emits the full 17-doc surface. **Live-cluster reconcile
of the emitted CRs through the KOG is out of scope for this chart** (it is the KOG's
own separately-gated step; KOG PR #5 records an in-cluster e2e of the ladder).

### Remaining / not-in-scope
- Live in-cluster reconcile of this blueprint's composition end-to-end (kind).
- LDAP as a *brokered* provider via a dedicated broker helper (today expressible
  through the generic `brokers[]` `config` passthrough).
- SAML broker convenience fields (again expressible via `config` passthrough).
