# Authentik Access: Groups, Membership and App Bindings

Who may use which app is split between Terraform and the owner. Do not blur the two.

## Terraform owns (in `terraform/authentik`)

- **Creating groups.** `admin`, `house` (named `home` in Authentik), `external` (`groups.tf`),
  `media` (`access.tf`) and one group for client applications (`groups.tf`). Do **not** add per-app
  or per-host groups.
- **Binding groups to applications** (`access.tf`). Admins are admitted everywhere; `house` is
  admitted to every app except the explicit admin-only list; `media` is admitted to Seerr,
  Calibre-Web, BookLore and decide; `external` gets Cloudflare login only. Plex has its own accounts
  and is not behind Authentik.
- **Cloudflare Access** (`terraform/cloudflare/tunnels`) must also allow the group on a public host.
- Group resources must keep `ignore_changes = [users]` so Terraform never touches who is in them.

## The owner owns (Authentik UI, or CLI)

- **Group membership** (who is in each group).
- **Per-user app bindings** (one person granted one app directly, without a group).

Never put people or their memberships in Terraform. The one user it manages is the machine account
`agentgateway-terraform` (`terraform/authentik/agentgateway.tf`): no group, a single binding to the
portal app. Never assign a user to a group or bind a user
to an app on your own initiative. Only do it when the owner explicitly tells you to, and then
do it directly in Authentik (`kubectl -n ingress exec -i deploy/authentik-server -- ak shell`
or the API), not through Terraform. Say what you changed.

## Client applications

Client apps and their deployment live in a separate private infrastructure repository. Only their
sign-in is here: the client group, the client flow and its guard (`client_sign_in.tf`,
`client_guard.tf`) and a second Cloudflare Access login (`cloudflare_access_clients.tf`). This
repository is public: **never write a client's name** in it, including branch names, commit messages
and pull requests.

## Related rules

- Verified email is enforced on the two provider authorization flows, not per app.
- Administrators sign in with a passkey only.
- Never delete Authentik audit events or other security logs, including events from your own tests.
  Ask before creating test users in the live Authentik; delete the users afterwards, not the events.
- Keep this file free of real group names, addresses and domains (see `privacy.md`).
