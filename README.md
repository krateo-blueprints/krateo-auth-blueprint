# krateo-auth-blueprint

Auth-provisioning blueprints for Krateo. Each blueprint is a standalone Krateo
`CompositionDefinition` plus a Helm chart that renders **Krateo AuthN** custom
resources into a target cluster.

## What is this

A chart repository of three auth-provisioning blueprints, published as separate OCI
Helm charts on one shared tag:

| Blueprint | Chart / Kind | Renders |
|---|---|---|
| [`basic`](blueprints/basic/chart/README.md) | `krateo-auth-basic` / `KrateoAuthBasic` | `basic.authn.krateo.io/v1alpha1 User` per user (+ a `kubernetes.io/basic-auth` Secret unless a Secret is referenced) |
| [`github`](blueprints/github/chart/README.md) | `krateo-auth-github` / `KrateoAuthGithub` | `oauth.authn.krateo.io/v1alpha1 OAuthConfig` + a `templates.krateo.io/v1 RESTAction` (identity via `GET /user`, groups via org-team GraphQL) + endpoint Secrets |
| [`keycloak`](blueprints/keycloak/README.md) | `krateo-auth-keycloak` / `KrateoAuthKeycloak` | a Keycloak realm + client(s) + optional upstream-IdP brokers + optional MFA/step-up flows via the keycloak KOG, plus one `oidc.authn.krateo.io/v1alpha1 OIDCConfig` |

`basic` and `github` are **Family-1 / direct**: applied directly to
the target Krateo, they render AuthN CRs and AuthN talks to the upstream directly —
no Job, because there is no remote child cluster to reach. `keycloak` is **Family-2
/ brokered**: Keycloak is the IdP, provisioned as code, and AuthN does OIDC against
the realm only. See [docs/overview.md](docs/overview.md).

## Install

Register a blueprint by applying its `CompositionDefinition` to the target Krateo:

```console
$ kubectl apply -f blueprints/github/compositiondefinition.yaml
```

Krateo's core-provider installs the chart's derived CRD (Kind = chart name
CamelCased); you then create an instance of that Kind. Or render any chart
standalone for inspection:

```console
$ helm lint blueprints/github/chart
$ helm template rel blueprints/github/chart --namespace krateo-system
```

Full install and per-strategy provisioning: [docs/usage.md](docs/usage.md).

**Listing compositions.** Use the fully-qualified resource, for example `kubectl get krateoauthgithubs.composition.krateo.io -A` (likewise `krateoauthbasics.composition.krateo.io` and `krateoauthkeycloaks.composition.krateo.io`; the resource is the lower-cased, pluralised Kind above, in group `composition.krateo.io`). Do not rely on short names: `kubectl get authn` lists the AuthN configuration CRDs (`*.authn.krateo.io`), which declare the category `authn`, and kubectl resolves a category before a resource name, so it does not list these compositions.

## Configure

Each chart is configured by its `chart/values.yaml`, fully typed by
`chart/values.schema.json` — the same schema Krateo derives the composition's CRD
from. The whole surface of all three charts is documented in
[docs/configuration.md](docs/configuration.md), and the CRD/CR contract in
[docs/api.md](docs/api.md).

**No real secrets live in this repo.** Basic-auth passwords, the GitHub OAuth App
client secret, upstream broker secrets, and the Keycloak RP client secret are all
provided out-of-band — preferably via external-secrets — and referenced by a Secret
selector, never inlined.

## Examples

- [examples/basic-users](examples/basic-users/README.md) — a renderable
  `krateo-auth-basic` example: two users, one per credential path.
- `blueprints/keycloak/samples/values-basic.yaml` and `…/values-mfa-otp.yaml` —
  worked `keycloak` inputs (`policy: none` vs. the full OTP step-up ladder).

More in [docs/examples.md](docs/examples.md).

## Docs

The full documentation bundle lives under [docs/](docs/index.md):

- [index](docs/index.md) — the map of the bundle
- [overview](docs/overview.md) — the family taxonomy and per-blueprint anatomy
- [usage](docs/usage.md) — install, register, provision each strategy
- [configuration](docs/configuration.md) — every value of all three charts
- [api](docs/api.md) — the CompositionDefinition CRD and the AuthN/KOG CRs rendered
- [examples](docs/examples.md) — the runnable example and worked samples
- [release](docs/release.md) — how a tag ships every chart to GHCR
- [log](docs/log.md) — curated history
- [llms.txt](docs/llms.txt) — the file index of this bundle

## Develop & release

On a semver tag (`X.Y.Z`, no `v` prefix) `.github/workflows/release-oci.yaml`
calls the org-wide `release-oci` workflow, which packages every
`blueprints/*/chart` and pushes each to GHCR as an OCI Helm artifact:
`oci://ghcr.io/krateo-blueprints/charts/<chart-name>:X.Y.Z`. Each `Chart.yaml`
carries the `CHART_VERSION` placeholder and the tag is the published version, so
there is nothing to bump before tagging. `.github/workflows/lint.yaml` runs on every
PR: `helm lint`, a two-render determinism check, a hook-free check, a sample-values
render, and the shared `lint-docs` documentation-standard linter. Full runbook:
[docs/release.md](docs/release.md).
