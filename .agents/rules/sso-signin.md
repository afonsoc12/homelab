# Sign-in: single sign-on through Authentik

Every app with a user interface signs people in through Authentik, and nothing else. Use a proper
SSO login whenever the app supports one, and avoid putting the Authentik proxy in front of an app
if there is any alternative.

The only exceptions are the ones the owner has accepted, recorded in the migration tracker. Client
applications use a separate sign-in (see `authentik-access.md`). A new provider must use the shared
authorization flows, so the client guard covers it.

## Preference order

1. **Native OIDC, OAuth or SAML.** The ingress points straight at the app. No proxy.
2. **LDAP against Authentik's LDAP outpost,** when that is the only protocol the app speaks. It is
   still better than a proxy. It has no passkeys and shows the app's own password form, so only use it
   when nothing in step 1 exists.
3. **Proxy with header sign-in** (the app trusts a username header the Authentik proxy sets), only
   when the app supports it. The app's own login is off. The proxy stays, so also restrict who can
   reach the app with a network policy: header trust is only safe if nothing but the proxy can connect.
4. **Proxy as the only gate,** for apps with no SSO of any kind. Say why in the pull request.

Check the app's upstream documentation for the exact version we run before choosing; do not assume an
app lacks SSO. Some features are paid-only (note when so).

## Whichever protocol an app uses

- Turn local sign-in **off** in the app's own config, in the same change that turns SSO on. Where the
  app can send people straight to single sign-on, turn that on too.
- No default admin account, password, token or key in values or in the app's database. Delete the
  default user; if it is the owner's account, keep the account but remove or invalidate its stored
  password so only SSO works. Map existing users to Authentik accounts by email or username instead
  of creating new ones.
- Turn off self-registration. Access is decided by the Authentik group bindings (see
  `authentik-access.md`), not inside the app: only members of the bound groups can sign in, with no
  per-user exceptions unless the owner asks.
- **Order matters:** first link the owner's existing app account to their Authentik identity and
  confirm the sign-in works, then switch local sign-in off and remove the password. Many apps only
  link accounts they created through SSO, so removing the password first can lock the owner out.
- Some apps create a new empty user for any identity they do not know (header sign-in does). Align the
  existing account's identifier with the Authentik one first, so nobody lands in an empty account.

## Checks before finishing

- Render the chart and confirm the ingress backend and the local-login setting.
- Confirm the app rejects password sign-in and that Authentik sign-in works.
- For header sign-in, attack-test it: forged headers from pods in the same and other namespaces and
  from the public route must all fail.
- Keep the migration tracker up to date (see below).

## The migration tracker

The tracker is a local spreadsheet, `.agents/plans/auth-migration/apps.csv`, listing every app, how it
signs in and what is left, with a short `PLAN.md` beside it. **Never commit it.** `.agents/plans/` is
git-ignored, so it exists only in the main checkout, not in worktrees. Agents keep it up to date: update the app's row whenever its sign-in
changes.
