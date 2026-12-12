# Authentik Access: Groups, Membership and App Bindings

Who may use which app is split between Terraform and the owner. Do not blur the two.

## Terraform owns (in `terraform/authentik`)

- **Creating groups.** There are only four: `admin`, `house`, `external`, `media`
  (`groups.tf`, `access.tf`). Do **not** add per-app or per-host groups.
- **Binding groups to applications** in one table (`access.tf`). Admins are admitted
  everywhere; `house` is admitted to every app except the explicit admin-only list;
  `media` is admitted to the media apps; `external` gets Cloudflare login only.
- Group resources must keep `ignore_changes = [users]` so Terraform never touches who is in them.

## The owner owns (Authentik UI, or CLI)

- **Group membership** (who is in admin, house, external or media).
- **Per-user app bindings** (one person granted one app directly, without a group).

Never put people or their memberships in Terraform. The one user it manages is the machine account
`agentgateway-terraform` (`terraform/authentik/agentgateway.tf`): no group, a single binding to the
portal app. Never assign a user to a group or bind a user
to an app on your own initiative. Only do it when the owner explicitly tells you to, and then
do it directly in Authentik (`kubectl -n ingress exec -i deploy/authentik-server -- ak shell`
or the API), not through Terraform. Say what you changed.

## Related rules

- Verified email is enforced on the two provider authorization flows, not per app.
- Administrators sign in with a passkey only.
- Never delete Authentik audit events or other security logs, including events from your own tests.
  Ask before creating test users in the live Authentik; delete the users afterwards, not the events.
- Keep this file free of real group names, addresses and domains (see `privacy.md`).
