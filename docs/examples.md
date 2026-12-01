---
type: ExampleIndex
title: krateo-auth-blueprint — examples
description: Index of the runnable examples under examples/, plus the worked keycloak samples that ship beside the keycloak chart.
resource: oci://ghcr.io/krateo-blueprints/charts
tags: [examples, krateo, authn, blueprint]
timestamp: 2026-08-11T00:00:00Z
---

# Examples

- [examples/basic-users](../examples/basic-users/README.md) — a complete,
  renderable values set for the `basic` blueprint (`krateo-auth-basic`): two users,
  one per credential path (an inline demo password vs. a `passwordSecretRef`),
  showing the exact CRs the chart emits and how to make the referenced Secret real.

## More worked inputs in the repo

The `keycloak` blueprint ships two worked values files beside its chart, driving
the two ends of its surface:

- `blueprints/keycloak/samples/values-basic.yaml` — realm + client + `OIDCConfig`
  only (`policy: none`).
- `blueprints/keycloak/samples/values-mfa-otp.yaml` — the full OTP step-up ladder,
  an ACR-aware client, and a GitHub broker (17 rendered documents).

Render either with `helm template acme blueprints/keycloak/chart -f <sample>`
([usage](./usage.md)). Each blueprint's own `chart/README.md` (and the keycloak
`README.md` / `design.md`) carries per-blueprint worked inputs as well.
