# krateo-auth-basic

Krateo AuthN **basic** (username/password) user provisioning.

This is a standalone Family-1 / **direct** auth-provisioning blueprint.
It is applied **directly to the target Krateo** and simply
renders Krateo AuthN custom resources into the cluster — there is no Job,
because there is no remote child cluster to reach.

## What it renders

For each entry in `users[]`:

- a `basic.authn.krateo.io/v1alpha1` **User** (`spec.displayName`,
  `spec.avatarURL`, `spec.groups`, `spec.passwordRef`), and
- unless `passwordSecretRef` is provided, a `kubernetes.io/basic-auth`
  **Secret** (`<username>-basic-auth`) holding `username`/`password`.

All objects are created in the release's namespace. AuthN reads Users only from the namespace it runs in
(usually `krateo-system`), so install the chart there.

**Ordering this chart decides who can sign in and with which groups. Give the right to order it only to
platform administrators.**

## Inputs

| Field | Required | Description |
|---|---|---|
| `avatarURL` | no | Value for every `User.spec.avatarURL` (CRD-required). Default `""`. |
| `users[].username` | **yes** | Login name; also the User/Secret name. |
| `users[].password` | one-of | Inline plaintext password. **Demo only.** |
| `users[].passwordSecretRef` | one-of | `{name, key?}` of an existing Secret in the release's namespace. Preferred. |
| `users[].displayName` | no | Defaults to `username`. |
| `users[].groups` | no | Krateo groups (bound to roles by RBAC). |

Provide **exactly one** of `password` or `passwordSecretRef` per user.

## Security

- **Inline `password` is demo-only.** It is visible in the CompositionDefinition
  / Composition spec and in the rendered Secret's `stringData`.
- For real installs use **`passwordSecretRef`** pointing at a Secret managed by
  **external-secrets** (or created out-of-band), e.g.:

  ```
  kubectl create secret generic alice-basic-auth \
    --namespace krateo-system \
    --type=kubernetes.io/basic-auth \
    --from-literal=username=alice \
    --from-literal=password='<REAL_PASSWORD>'
  ```

  then reference it:

  ```yaml
  users:
    - username: alice
      displayName: Alice Example
      groups: [devs]
      passwordSecretRef:
        name: alice-basic-auth
        key: password
  ```
