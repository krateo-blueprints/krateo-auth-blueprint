---
type: Architecture
title: krateo-auth-blueprint — overview
description: What the auth blueprints are and how they are built — the direct-vs-brokered family taxonomy, the anatomy of a CompositionDefinition-plus-chart blueprint, and what each of the three blueprints renders into a Krateo AuthN install.
resource: oci://ghcr.io/krateo-blueprints/charts
tags: [krateo, authn, blueprint, keycloak, oauth]
timestamp: 2026-08-11T00:00:00Z
---

# Overview

`krateo-auth-blueprint` packages Krateo authentication as **blueprints**: each is
a Krateo `CompositionDefinition` plus a Helm chart that renders **Krateo AuthN**
custom resources into a target cluster. Applying a blueprint's composition is how
an operator turns "I want GitHub login" or "I want a Keycloak realm per Org" into
the AuthN CRs that make it real — no hand-written manifests, no click-ops.

## What a blueprint is

Every blueprint in this repo has the same two-file spine:

- `compositiondefinition.yaml` — a `core.krateo.io/v1alpha1 CompositionDefinition`
  that registers the chart with Krateo. Its `spec.chart.url` is the published OCI
  chart and `spec.chart.version` is the exact version to install. Krateo's
  core-provider turns this into a generated CRD whose **Kind** is the chart name
  CamelCased (`krateo-auth-basic` → `KrateoAuthBasic`) and whose schema is derived
  from the chart's `values.schema.json`.
- `chart/` — the Helm chart the composition installs. Its `values.schema.json` is
  mandatory: it both validates input and determines how the generated CRD is
  typed. The templates render AuthN CRs; nothing in the chart mutates the cluster
  by itself — the composition-dynamic-controller reconciles the rendered objects.

The chart is deliberately **hook-free and deterministic**: the Krateo
composition-dynamic-controller ServiceAccount cannot get/delete Helm hook Jobs, so
a hooked chart never converges, and any `randAlphaNum`/`uuidv4`/`now` value that
reached a manifest would make two renders differ and drive reconcile churn. CI
renders each chart twice and diffs the output, and greps the render for
`helm.sh/hook`, to keep both invariants ([release](./release.md)).

## The family taxonomy

Auth-provisioning blueprints fall into two families. The dividing line is **who
the Krateo AuthN service ultimately talks to**.

**Family 1 — direct.** The blueprint is applied directly to the target Krateo and
simply renders AuthN CRs; AuthN talks to the upstream identity provider directly.
There is **no Job**, because there is no remote child cluster to reach. The
`basic` and `github` blueprints are Family 1.

**Family 2 — brokered.** Keycloak is the IdP, provisioned *as code*: the blueprint
emits a Keycloak realm, client(s), optional upstream-IdP brokers and optional
MFA/step-up flows through the keycloak KOG, then points AuthN at that realm with a
single `OIDCConfig`. AuthN does OIDC against the **realm only**; Keycloak brokers
every upstream (GitHub/SAML/LDAP). The `keycloak` blueprint is Family 2 and is the
CMP default for Orgs — one realm per Org, uniform MFA/policy across upstreams
(`blueprints/keycloak/design.md`).

The load-bearing contrast is "same upstream provider, direct vs. brokered": GitHub
can appear in both families. In `github` (Family 1) AuthN points *at GitHub*; in
`keycloak` (Family 2) GitHub becomes a `KeycloakIdentityProvider` broker inside the
realm and AuthN points *at Keycloak*. Family 2 buys uniform, as-code MFA/authz
policy across every upstream, at the cost of running Keycloak.

## `basic` — username/password Users

The simplest blueprint. For each entry in `users[]` it renders a
`basic.authn.krateo.io/v1alpha1 User` and — unless the user supplies a
`passwordSecretRef` — a `kubernetes.io/basic-auth` Secret named
`<username>-basic-auth` holding the password. AuthN validates the supplied
credential against the Secret named by the User's `passwordRef`.

Inline `password` is **demo-only**: it is visible in the composition spec and in
the rendered Secret's `stringData`. Real installs use `passwordSecretRef` pointing
at a Secret managed by external-secrets ([configuration](./configuration.md)).

## `github` — GitHub login

GitHub login is **not** a first-class AuthN strategy. It is the generic `oauth`
strategy pointed at GitHub's OAuth endpoints, plus a Snowplow `RESTAction` that
turns the issued GitHub token into an identity and the user's org-team membership.
The chart renders:

- an `oauth.authn.krateo.io/v1alpha1 OAuthConfig` named `github` — client id,
  `clientSecretRef`, GitHub `authURL`/`tokenURL`, `redirectURL`, `scopes`, login-
  button `graphics`, and `restActionRef → github-groups`;
- a `templates.krateo.io/v1 RESTAction` named `github-groups` — a `GET /user` step
  for identity and a GraphQL step against `organization(login:"<org>")` for the
  user's team slugs (the org is injected from `.Values.organization`, never
  hardcoded); each team slug becomes one Krateo group, which native RBAC binds to
  roles;
- two endpoint **Secrets** (`github-api`, `github-graphql-api`) holding the API
  base URLs; and
- optionally (`renderExampleClientSecret=true`) a placeholder client-secret Secret
  with a dummy value, for shape reference only.

The real OAuth App client secret is **never** rendered by this chart — it is
referenced from a Secret provided out-of-band ([configuration](./configuration.md)).

## `keycloak` — Keycloak-brokered (Family 2)

Composes the [keycloak KOG](https://github.com/krateo-blueprints/krateo-keycloak-operator-kog)
(chart `0.3.0`, API group `keycloak.ogen.krateo.io/v1alpha1`) into the whole
Family-2 surface, in dependency order:

1. a `KeycloakRealm` (attrs + optional OTP/WebAuthn policy + optional browser-flow
   binding);
2. one or more `KeycloakClient`s (at least the Krateo authn RP; inline protocol
   mappers; optional ACR→LoA attributes);
3. optional upstream-IdP `KeycloakIdentityProvider` brokers (+ their
   `KeycloakIdentityProviderMapper`s), one per `brokers[]`;
4. optional MFA: a `KeycloakRequiredAction`, a `KeycloakAuthenticationFlow`
   (`<realm>-browser-mfa`), and a step-up ladder of `KeycloakAuthenticationExecution`s
   (LoA1 password → LoA2 second factor, `acr=2` tokens); and
5. exactly one `oidc.authn.krateo.io/v1alpha1 OIDCConfig` whose `discoveryURL` is
   derived from `keycloak.baseUrl` + the realm name.

The MFA surface (required actions / flow / executions / realm policy) renders
**only when `realm.mfa.policy != none`** (or `realm.mfa.renderFlow: true`); with
`policy: none` the chart emits just realm + client(s) + brokers + `OIDCConfig`. The
realm's `browserFlow` binding is emitted only when `realm.mfa.bindBrowserFlow:
true` — keep it `false` on the first apply so the flow converges before the realm
references its alias, then flip it on a later apply.

`realm.mfa.policy` is a **mechanism preset**: `otp`, `webauthn`, and
`webauthn-passwordless` each seed a realm policy block and pick a second-factor
authenticator, and `realm.otpPolicy` / `realm.webAuthnPolicy` deep-override it
field by field. See `blueprints/keycloak/design.md` for the full CR chain,
ordering rules, and the Org→realm mapping.

## Trust boundary

No real secrets live in this repo. Basic-auth passwords, the GitHub OAuth App
client secret, and the Keycloak RP client secret are all provided out-of-band —
preferably materialized by external-secrets — and referenced by a Secret selector,
never inlined. Publishing a blueprint chart and applying its `CompositionDefinition`
are deliberately operator/CI steps.
