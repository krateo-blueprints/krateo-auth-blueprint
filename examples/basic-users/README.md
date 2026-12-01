---
type: Example
title: basic-users — provision two Krateo AuthN basic users
description: A complete, renderable values set for the krateo-auth-basic blueprint — one user with an inline demo password and one referencing an existing Secret — showing the two credential paths and the exact CRs the chart emits.
resource: oci://ghcr.io/krateo-blueprints/charts/krateo-auth-basic
tags: [example, krateo, authn, basic-auth]
timestamp: 2026-08-11T00:00:00Z
---

# basic-users

A complete example of the `basic` blueprint (`krateo-auth-basic`): two users, one
per credential path. It is the shape CI renders on every PR.

- **alice** — an inline (demo-only) `password`. The chart renders her
  `basic.authn.krateo.io/v1alpha1 User` **and** a `kubernetes.io/basic-auth`
  Secret (`alice-basic-auth`) holding the password.
- **bob** — a `passwordSecretRef` pointing at an existing Secret. The chart renders
  only his `User` (`passwordRef` points at the referenced Secret); no Secret is
  rendered for him.

The [values.yaml](./values.yaml) beside this README is the input. Inline passwords
are **demo only** (they appear in the rendered Secret's `stringData` and in the
composition spec); real installs use `passwordSecretRef` with a Secret materialized
by external-secrets — see [configuration](../../docs/configuration.md).

## Render it

From the repo root:

```console
$ helm template rel blueprints/basic/chart --namespace krateo-system \
    -f examples/basic-users/values.yaml
```

It emits three documents — the `Secret` for alice, plus a `User` for alice and one
for bob:

```console
$ helm template rel blueprints/basic/chart --namespace krateo-system \
    -f examples/basic-users/values.yaml | grep '^kind:' | sort | uniq -c
   1 kind: Secret
   2 kind: User
```

## Make bob's Secret real

`bob` references `bob-basic-auth` but does not create it — that is the point of the
`passwordSecretRef` path. Create it out-of-band (or let external-secrets own it):

```console
$ kubectl create secret generic bob-basic-auth \
    --namespace krateo-system \
    --type=kubernetes.io/basic-auth \
    --from-literal=username=bob \
    --from-literal=password='<REAL_PASSWORD>'
```
