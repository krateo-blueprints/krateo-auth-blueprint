---
type: Runbook
title: krateo-auth-blueprint — release
description: How a release ships — one semver tag packages every blueprint chart under blueprints/*/chart and pushes each to GHCR as an OCI Helm artifact, through the shared release-oci workflow, and the PR-time lint gate.
resource: oci://ghcr.io/krateo-blueprints/charts
tags: [release, oci, ghcr, helm]
timestamp: 2026-08-11T00:00:00Z
---

# Release

One plain-semver tag (`X.Y.Z`, **no** `v` prefix) releases every blueprint chart in
the repo. The tag push triggers `.github/workflows/release-oci.yaml`, which calls the
org-wide reusable `release-oci` workflow
(`krateo-platformops/.github`, `release-oci.yaml`, pinned by commit).

## What a tag ships

`release-oci` discovers every `blueprints/*/chart` and, for each one:

1. stamps the `CHART_VERSION` placeholder in `Chart.yaml` (and in the blueprint's
   `compositiondefinition.yaml`) with the tag, so the tag **is** the published
   version: every chart carries `version: CHART_VERSION` and nothing is bumped by
   hand;
2. packages the chart together with its `compositiondefinition.yaml`, and checks the
   package (the version is stamped, the CompositionDefinition installs
   `oci://ghcr.io/krateo-blueprints/charts/<chart>` at that version);
3. pushes it to `oci://ghcr.io/krateo-blueprints/charts`. A published version is
   immutable: a re-run skips a package whose contents are identical and refuses one
   whose contents differ.

The published artifacts:

```
oci://ghcr.io/krateo-blueprints/charts/krateo-auth-basic:X.Y.Z
oci://ghcr.io/krateo-blueprints/charts/krateo-auth-github:X.Y.Z
oci://ghcr.io/krateo-blueprints/charts/krateo-auth-keycloak:X.Y.Z
```

All three charts release on the same version. The charts are not sent to the
krateo-blueprints helm index (`index_channel: none`), as before.

Two jobs of `release-oci.yaml` are this repository's own: the commit being released
must have a successful `lint.yaml` run, and the packages built must be exactly the
three charts above. After the push, a `release-assets` job attaches each stamped
CompositionDefinition to the GitHub release
(`compositiondefinition-<blueprint>.yaml`); they are applied by hand to register a
version.

## Steps

```console
$ git tag X.Y.Z && git push origin X.Y.Z
```

Then verify the workflow went green and the artifacts exist:

```console
$ helm show chart oci://ghcr.io/krateo-blueprints/charts/krateo-auth-basic --version X.Y.Z | head -3
```

To rehearse without publishing, dispatch the `release-oci` workflow with a
`chart_version`: `dry_run` defaults to true, which builds and checks everything and
pushes nothing.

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
