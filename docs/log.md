---
type: Log
title: krateo-auth-blueprint — log
description: Curated chronological history of krateo-auth-blueprint — notable changes and decisions, not a generated changelog.
resource: oci://ghcr.io/krateo-blueprints/charts
tags: [log, history]
timestamp: 2026-08-11T00:00:00Z
---

# Log

Curated history; release notes live in GitHub Releases.

## 2026-12-26 — the charts create their objects in the release's namespace

- **Breaking:** the namespace fields are gone: `namespace` and `users[].passwordSecretRef.namespace` (basic), `namespace`
  and `clientSecretRef.namespace` (github), `orgMapping.namespace` and `authn.clientSecretRef.namespace` (keycloak).
  Install the charts in the namespace AuthN runs in. Before you update a release in another namespace: its objects move,
  and AuthN no longer finds them there. A Secret you refer to must be in the release's namespace.
- **Added:** who should have the right to order the charts.

## 2026-12-24 — keycloak: the portal's callback and sign-out addresses

- **Added:** `clients[].postLogoutRedirectUris`, the addresses Keycloak may send the browser to after a sign-out. The example
  values list the portal's `/login`. Without it a sign-out from the portal ended on Keycloak's "Invalid redirect uri" page.
- **Fixed:** the example client registered `/auth/oidc`, while `authn.redirectURI` is `/auth?kind=oidc`. A sign-in with the
  example values was refused. Values of your own aren't affected.

## 2026-12-19 — keycloak: `groupsFullPath`

The `keycloak` blueprint gains the top-level value `groupsFullPath` (default
`false`), the single source of `"full.path"` on every `oidc-group-membership-mapper`:
`false` keeps bare group names, `true` emits Keycloak full paths (`/admins`) for the
platform's full-path switch. The default render is unchanged, and a mapper whose own
config sets `"full.path"` keeps it. The hard-coded `"full.path": "false"` is gone
from the default values and both samples.

## 2026-08-11 — Documentation Standard adoption

The repo adopts the Krateo Documentation Standard: the invariant `docs/` bundle
(`index`/`overview`/`usage`/`configuration`/`api`/`examples`/`release`/`log` +
`llms.txt`), a runnable `examples/basic-users`, a rewritten `README.md` with the six
standard sections, and the shared `lint-docs` check wired into `lint.yaml`. Part of
krateo-platformops/installer#52.

## keycloak — Family-2 surface complete

The `keycloak` blueprint renders the whole Family-2 (Keycloak-brokered) surface:
realm (+ OTP/WebAuthn policy + browser-flow binding), client(s) (+ inline mappers +
ACR→LoA), upstream-IdP brokers (+ mappers), the `CONFIGURE_TOTP` required action,
the `<realm>-browser-mfa` flow and its step-up execution ladder (LoA1 password →
LoA2 second factor, `acr=2` tokens), and the terminal authn `OIDCConfig`. It
composes the keycloak KOG (chart `0.3.0`, API group
`keycloak.ogen.krateo.io/v1alpha1`); the flows/MFA CRs landed with KOG PRs #3 + #5.
`helm lint` and `helm template` are clean; the OTP sample emits 17 documents. See
`blueprints/keycloak/design.md`.

## Family-1 blueprints — basic + github

The two direct blueprints: `basic` provisions
`basic.authn.krateo.io/v1alpha1` Users (+ per-user `kubernetes.io/basic-auth`
Secrets on the inline-password path), and `github` renders the generic `oauth`
`OAuthConfig` pointed at GitHub plus the `github-groups` RESTAction that turns an
issued GitHub token into an identity (`GET /user`) and org-team-derived groups
(GraphQL). Both are applied directly to the target Krateo — no Job, because there
is no remote child cluster to reach. No real secrets in the repo: passwords and the
OAuth App client secret are referenced from out-of-band Secrets, never inlined.
