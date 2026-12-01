---
type: Runbook
title: krateo-auth-blueprint — release
description: How a release ships — one semver tag packages every blueprint chart under blueprints/*/chart and pushes each to GHCR as an OCI Helm artifact, with the tag-equals-Chart.yaml-version guard and the PR-time lint gate.
resource: oci://ghcr.io/krateo-blueprints/charts
tags: [release, oci, ghcr, helm]
timestamp: 2026-08-11T00:00:00Z
---

# Release

One plain-semver tag (`X.Y.Z`, **no** `v` prefix) releases every blueprint chart in
the repo. The tag push triggers `.github/workflows/release-tag.yaml`.

## What a tag ships

`release-tag.yaml` iterates every `blueprints/*/chart`, and for each one:

1. reads `name` and `version` from its `Chart.yaml`;
2. **guards** that the git tag equals the chart's `version` — the workflow errors
   out if `X.Y.Z` does not match `Chart.yaml`'s literal `version`, so a published
   artifact tag always equals the chart version;
3. `helm package`s the chart and `helm push`es it to
   `oci://ghcr.io/<owner>/charts` — the registry namespace is derived from the
   repository owner (lowercased), so `GITHUB_TOKEN` writes only its own namespace
   and a hardcoded org would 403 if the repo moved.

The published artifacts:

```
oci://ghcr.io/krateo-blueprints/charts/krateo-auth-basic:X.Y.Z
oci://ghcr.io/krateo-blueprints/charts/krateo-auth-github:X.Y.Z
oci://ghcr.io/krateo-blueprints/charts/krateo-auth-keycloak:X.Y.Z
```

Because the tag must equal each `Chart.yaml` version, **all three charts release on
the same version** — bump each `Chart.yaml`'s `version` to the intended `X.Y.Z`
before tagging.

## Steps

```console
$ git tag X.Y.Z && git push origin X.Y.Z
```

Then verify the workflow went green and the artifacts exist:

```console
$ helm show chart oci://ghcr.io/krateo-blueprints/charts/krateo-auth-basic --version X.Y.Z | head -3
```

After the charts are published, bump each blueprint's `compositiondefinition.yaml`
`spec.chart.version` to `X.Y.Z` on `main` — the registration must point at a
version that exists.

## PR-time checks

`.github/workflows/lint.yaml` runs on every PR to `main`:

- `helm lint` for every `blueprints/*/chart`;
- a **determinism** check — each chart is rendered twice and the outputs diffed;
  any `randAlphaNum`/`uuidv4`/`now` value reaching a manifest makes the two renders
  differ and fails (it would cause reconcile churn);
- a **hook-free** check — the render is grepped for `helm.sh/hook`; the Krateo
  composition-dynamic-controller ServiceAccount cannot get/delete hook Jobs, so a
  hooked chart never converges;
- a sample-values render of `basic` and `github` whose emitted kinds are asserted;
  and
- the shared documentation-standard linter, `lint-docs`.

## Publishing model

Consumers install by explicit `--version`; nothing tracks `latest`. Every OCI
chart tag is immutable — the workflow never publishes a mutable tag.
