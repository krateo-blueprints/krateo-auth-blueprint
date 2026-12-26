# krateo-auth-github

Krateo AuthN **GitHub login** provisioning.

This is a standalone Family-1 / **direct** auth-provisioning blueprint.
It is applied **directly to the target Krateo** and renders
Krateo AuthN custom resources into the cluster — there is no Job, because there
is no remote child cluster to reach.

GitHub login in Krateo AuthN is **not** a first-class strategy. It is the
generic `oauth` strategy pointed at GitHub's OAuth endpoints, plus a Snowplow
`RESTAction` that converts the issued GitHub token into a user identity and the
user's org/team membership (Krateo groups).

## What it renders

- `oauth.authn.krateo.io/v1alpha1` **OAuthConfig** `github` — client id,
  `clientSecretRef`, GitHub `authURL`/`tokenURL`, `redirectURL`, `scopes`, and
  `restActionRef -> github-groups`.
- `templates.krateo.io/v1` **RESTAction** `github-groups` — `GET /user` for
  identity and a GraphQL query against `organization(login:"<organization>")`
  for the user's team slugs (groups). The org is injected from
  `.Values.organization` (**not** hardcoded).
- Two endpoint **Secrets** `github-api` / `github-graphql-api` holding the API
  base URLs.
- Optionally (only if `renderExampleClientSecret=true`) a **placeholder**
  client-secret Secret — dummy value, for shape reference only.

All objects are created in the release's namespace. AuthN reads its sign-in configuration only from
the namespace it runs in (usually `krateo-system`), so install the chart there.

**Ordering this chart decides who can sign in and with which groups. Give the right to order it only to platform administrators.**

## Inputs

| Field | Required | Description |
|---|---|---|
| `clientID` | **yes** | GitHub OAuth App client id (public). |
| `clientSecretRef` | **yes** | `{name, key?}` of the Secret, in the release's namespace, holding the client secret. |
| `organization` | **yes** | GitHub org login to gate on; only its teams become Krateo groups. |
| `redirectURL` | **yes** | Must match the OAuth App Authorization callback URL. |
| `authURL` / `tokenURL` | no | GitHub OAuth endpoints (override for GHES). |
| `scopes` | no | Default `[read:user, read:org]`. |
| `apiURL` / `graphqlURL` | no | GitHub API base URLs. |
| `renderExampleClientSecret` | no | Render a placeholder client-secret Secret. Default `false`. |

## Setup

1. **Create a GitHub OAuth App** (org-owned if you want it org-managed). Set the
   Authorization callback URL to exactly your `redirectURL`
   (`https://<YOUR_KRATEO_HOST>/auth?kind=oauth`). Note the Client ID and
   generate a Client secret.
2. **Provide the client id** via `clientID`.
3. **Provide the client secret out-of-band — never commit it.** Preferred: an
   `ExternalSecret` (external-secrets) that materialises the Secret named in
   `clientSecretRef`. Direct alternative:

   ```
   kubectl create secret generic oauth-github-client-secret \
     --namespace krateo-system \
     --from-literal=clientSecret='<REAL_CLIENT_SECRET>'
   ```

4. **Choose the org** via `organization` (e.g. `krateo-platformops`).

## How GitHub membership becomes Krateo groups

1. User clicks "Login with GitHub"; AuthN runs the OAuth flow against the
   endpoints in the OAuthConfig and receives a GitHub access token.
2. AuthN invokes the `github-groups` RESTAction with the token as `.token`.
3. The action resolves identity (`GET /user`) and the team slugs the user
   belongs to within `organization` (GraphQL).
4. Those team slugs are returned as the user's **groups**; native RBAC binds
   groups to roles. Users outside the org resolve to no org-derived groups.

## Security

- **No real secrets in this chart.** The client secret is external-only; the
  optional example Secret carries a dummy value and is off by default.
- The org login and client id are not secrets; placeholders keep the blueprint
  generic/reusable.
