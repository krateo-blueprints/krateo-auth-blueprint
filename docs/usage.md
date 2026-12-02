---
type: Usage
title: krateo-auth-blueprint — usage
description: How to install and use an auth blueprint — pull the chart from GHCR, register it as a Krateo CompositionDefinition, and provision each of the three auth strategies (basic, github, keycloak) with real inputs.
resource: oci://ghcr.io/krateo-blueprints/charts
tags: [krateo, install, compositiondefinition, authn, keycloak]
timestamp: 2026-08-11T00:00:00Z
---

# Usage

A blueprint is consumed in one of two ways: **as a Krateo composition** (the
intended path — apply its `CompositionDefinition`, then create an instance of the
generated CRD) or, for local inspection, **rendered directly with Helm**.

## Register a blueprint as a Krateo composition

Each blueprint ships a `CompositionDefinition` that points at its published chart.
Apply it to the target Krateo (namespace `krateo-system`):

```console
$ kubectl apply -f blueprints/github/compositiondefinition.yaml
```

```yaml
# blueprints/github/compositiondefinition.yaml
apiVersion: core.krateo.io/v1alpha1
kind: CompositionDefinition
metadata:
  name: krateo-auth-github
  namespace: krateo-system
spec:
  chart:
    url: oci://ghcr.io/krateo-blueprints/charts/krateo-auth-github
    version: "0.1.0"
```

Krateo's core-provider installs the chart's CRD; its **Kind** is the chart name
CamelCased (`krateo-auth-github` → `KrateoAuthGithub`) and its schema comes from
the chart's `values.schema.json`. You then create an instance of that generated
CRD whose spec is the values below, and the composition-dynamic-controller renders
and reconciles the AuthN CRs. See [api](./api.md) for the CRD shape.

`spec.chart.version` must be a version that exists in GHCR; publish the chart
first ([release](./release.md)).

## Render a blueprint with Helm (local inspection)

Every chart renders standalone, which is what CI checks on each PR:

```console
$ helm lint blueprints/github/chart
$ helm template rel blueprints/github/chart --namespace krateo-system
```

## `basic` — provision username/password Users

Supply `users[]`. For each user pass **exactly one** of `password` (inline, demo
only) or `passwordSecretRef` (an existing Secret, preferred):

```console
$ helm template rel blueprints/basic/chart --namespace krateo-system \
    --set 'users[0].username=alice' \
    --set 'users[0].displayName=Alice Example' \
    --set 'users[0].groups={devs}' \
    --set 'users[0].passwordSecretRef.name=alice-basic-auth' \
    --set 'users[0].passwordSecretRef.key=password'
```

For a real user, create the referenced Secret out-of-band (or let external-secrets
materialize it) and reference it — never commit an inline password:

```console
$ kubectl create secret generic alice-basic-auth \
    --namespace krateo-system \
    --type=kubernetes.io/basic-auth \
    --from-literal=username=alice \
    --from-literal=password='<REAL_PASSWORD>'
```

The [examples/basic-users](../examples/basic-users/README.md) example is a
complete, renderable set of values.

## `github` — provision GitHub login

1. **Create a GitHub OAuth App** (org-owned if you want it org-managed). Set its
   Authorization callback URL to exactly your `redirectURL`
   (`https://<YOUR_KRATEO_HOST>/auth?kind=oauth`). Note the Client ID; generate a
   Client secret.
2. **Deliver the client secret out-of-band — never commit it.** Preferably via an
   `ExternalSecret` that materializes the Secret named in `clientSecretRef`:

   ```console
   $ kubectl create secret generic oauth-github-client-secret \
       --namespace krateo-system \
       --from-literal=clientSecret='<REAL_CLIENT_SECRET>'
   ```

3. **Render/instantiate** with the public inputs:

   ```console
   $ helm template rel blueprints/github/chart --namespace krateo-system \
       --set clientID='Iv1.<your-app-client-id>' \
       --set clientSecretRef.name=oauth-github-client-secret \
       --set organization='<YOUR_GITHUB_ORG>' \
       --set 'redirectURL=https://<YOUR_KRATEO_HOST>/auth?kind=oauth'
   ```

At login, AuthN runs the OAuth flow, then invokes the `github-groups` RESTAction
with the issued token: `GET /user` resolves identity, and a GraphQL query returns
the user's team slugs within `organization` as Krateo **groups**. Users outside the
org resolve to no org-derived groups. RBAC binds groups to roles.

## `keycloak` — provision a Keycloak-brokered realm (Family 2)

Prerequisites (out of scope for the chart): the keycloak KOG installed, the per-Kind
`<Kind>Configuration` CRs present (the admin bearer token, delivered via
external-secrets), and a Secret holding the realm RP client secret referenced by
`authn.clientSecretRef`.

The chart is instantiated **once per Org** — `orgMapping.org` selects the Org,
`realm.name` is that Org's realm, `orgMapping.namespace` is where the CRs land. Two
worked values files ship under `blueprints/keycloak/samples/`:

```console
# realm + client + OIDCConfig only (policy=none):
$ helm template acme blueprints/keycloak/chart \
    -f blueprints/keycloak/samples/values-basic.yaml

# + the full OTP step-up ladder, an ACR-aware client, and a GitHub broker:
$ helm template acme blueprints/keycloak/chart \
    -f blueprints/keycloak/samples/values-mfa-otp.yaml
```

The MFA surface renders only when `realm.mfa.policy != none`. On the **first** apply
keep `realm.mfa.bindBrowserFlow: false` so the flow converges before the realm
references its alias, then flip it to `true` on a later apply. See
[configuration](./configuration.md) for every `keycloak` value and
`blueprints/keycloak/design.md` for the CR chain and ordering.

**Listing compositions.** Use the fully-qualified resource, for example `kubectl get krateoauthgithubs.composition.krateo.io -A` (likewise `krateoauthbasics.composition.krateo.io` and `krateoauthkeycloaks.composition.krateo.io`; the resource is the lower-cased, pluralised Kind above, in group `composition.krateo.io`). Do not rely on short names: `kubectl get authn` lists the AuthN configuration CRDs (`*.authn.krateo.io`), which declare the category `authn`, and kubectl resolves a category before a resource name, so it does not list these compositions.
