# Sign-in: OIDC only

Every app that has a user interface signs people in through Authentik, and nothing else.

## When an app supports OIDC or OAuth

- Use native OIDC. Do **not** put the Authentik proxy in front of it as well: that makes people sign
  in twice. The ingress points straight at the app's Service.
- Turn local sign-in **off** in the app's own config, in the same change that turns OIDC on
  (for example a "disable regular login" or "password login off" setting). Where the app can send
  people straight to single sign-on, turn that on too.
- No default admin account, password, token or key in values or in the app's database. Delete the
  default user; if it is the owner's account, keep the account but remove or invalidate its stored
  password so only OIDC works. Map existing users to Authentik accounts by email or username
  instead of creating new ones.
- Turn off self-registration. Access is decided by the Authentik group bindings (see
  `authentik-access.md`), not inside the app: only members of the bound groups can sign in, with no
  per-user exceptions unless the owner asks.
- **Order matters:** first link the owner's existing app account to their Authentik identity and
  confirm the Authentik sign-in works, then switch local sign-in off and remove the password.
  Many apps only link accounts they created through OIDC, so removing the password first can lock
  the owner out.

## When an app has no OIDC support

- Put it behind the Authentik proxy, which is then its only front door, and leave the app with no
  login of its own when it allows that. Remove any default admin credentials.

## Checks before finishing

- Render the chart and confirm the ingress backend and the local-login setting.
- Confirm the app rejects password sign-in and that Authentik sign-in works.
- Update the tracker row for the app (`.plans/auth-migration/apps.csv`) when it exists.
