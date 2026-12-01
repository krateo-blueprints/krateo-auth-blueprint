---
type: ChartRepo
title: krateo-auth-blueprint — index
description: The map of the krateo-auth-blueprint doc bundle — a chart repository of standalone Krateo auth-provisioning blueprints (basic, github, keycloak), each a CompositionDefinition plus Helm chart that renders Krateo AuthN custom resources into a target cluster.
resource: oci://ghcr.io/krateo-blueprints/charts
tags: [krateo, blueprint, authentication, authn, compositiondefinition]
timestamp: 2026-08-11T00:00:00Z
---

# krateo-auth-blueprint

`krateo-auth-blueprint` is a repository of **auth-provisioning blueprints** for
Krateo. Each blueprint is a self-contained pair — a Krateo
`CompositionDefinition` (`core.krateo.io/v1alpha1`) plus a Helm chart — that
renders **Krateo AuthN** custom resources into a target cluster. This repo ships
three of them, published as separate OCI Helm charts on one shared tag:

| Blueprint | Chart | Kind (derived) | Renders |
|---|---|---|---|
| [`basic`](../blueprints/basic/chart/README.md) | `krateo-auth-basic` | `KrateoAuthBasic` | `basic.authn.krateo.io/v1alpha1 User` per user (+ a `kubernetes.io/basic-auth` Secret unless a Secret is referenced) |
| [`github`](../blueprints/github/chart/README.md) | `krateo-auth-github` | `KrateoAuthGithub` | `oauth.authn.krateo.io/v1alpha1 OAuthConfig` + a `templates.krateo.io/v1 RESTAction` (identity via `GET /user`, groups via org-team GraphQL) + endpoint Secrets |
| [`keycloak`](../blueprints/keycloak/README.md) | `krateo-auth-keycloak` | `KrateoAuthKeycloak` | a Keycloak realm + client(s) + optional upstream-IdP brokers + optional MFA/step-up flows via the keycloak KOG, plus one `oidc.authn.krateo.io/v1alpha1 OIDCConfig` pointing at the realm |

## The bundle (start here)

- [overview](./overview.md) — the two auth-provisioning families (direct vs.
  brokered), the per-blueprint anatomy, and why every blueprint is
  a CompositionDefinition-plus-chart.
- [usage](./usage.md) — install a blueprint from GHCR, register it as a Krateo
  CompositionDefinition, and provision each auth strategy.
- [configuration](./configuration.md) — the whole values surface of all three
  charts, typed by each `values.schema.json`.
- [api](./api.md) — the `CompositionDefinition` CRD the blueprints are consumed
  as, plus the AuthN CRDs each one renders.
- [examples](./examples.md) — the runnable example under `examples/`.
- [release](./release.md) — how a tag packages and pushes every blueprint chart
  to GHCR.
- [log](./log.md) — curated history.
- [llms.txt](./llms.txt) — the file index of this bundle.

## Layout

```
blueprints/<name>/
  compositiondefinition.yaml   # core.krateo.io/v1alpha1 CompositionDefinition -> the chart
  chart/
    Chart.yaml
    values.yaml
    values.schema.json         # the typed input shape (drives the generated CRD)
    templates/
    README.md
  README.md / design.md        # (keycloak) the Family-2 spec and notes
  samples/                     # (keycloak) worked values files
```

Each blueprint is **standalone**: it is applied directly to the target Krateo and
renders AuthN CRs. There is no Job — a Job only exists in a self-service blueprint
that reaches *into* a remote child cluster, and none of these do
([overview](./overview.md)).
