# Moving the homelab to a new domain

The homelab moves from its previous domain to a new one. Neither name appears here: both are only in SOPS files.

Values files template the domain (`{{ .Values.domain }}`), so the change is confined to encrypted files, plus the
Cloudflare module, which manages **both** zones during the move:

| Secrets entry | Zone | Terraform |
|---------------|------|-----------|
| `zones.2` | New homelab zone | `zone_primary`, `dns_zone_primary`, `tunnels`, mail records. DNSSEC on |
| `zones.1` | Personal zone | Unchanged |
| `zones.0` | Previous homelab zone | `zone_homelab`, `dns_zone_homelab`. Kept until decommissioned |

!!! danger "Merging is the cutover"
    Argo CD syncs `master` on its own, so every app changes hostname as soon as the change is merged. Public
    hostnames of the previous domain stop working when `cloudflare` is applied. Plan a maintenance window.

## Before the window

1. **Sign-in lockout.** Passkeys are bound to the hostname they were registered on, so none of them work on the new
   one, and administrators sign in with a passkey only. Check that cluster access works without SSO
   (`kubectl`), because that is the way back in:

    ```bash
    kubectl -n ingress exec -i deploy/authentik-server -- ak create_recovery_key 30 <username>   # valid for 30 minutes
    ```

    Open the printed path on the new sign-in hostname and enrol a new passkey.

2. **Vaultwarden.** WebAuthn second factors are bound to the hostname too. Keep a recovery code or another second
   factor, take an export, and note that every client needs the new server URL.
3. **Accounts linked by issuer.** The OIDC issuer URL changes, and apps that store it with the user refuse the
   existing account. After the cutover, replace the old address in Vaultwarden (`sso_users.identifier`), Sure
   (`oidc_identities.issuer`) and InvoiceShelf (`sso_identities.issuer`), then restart them. Bambuddy (`settings`)
   and InvoiceShelf (`file_disks`) also store their own address.
4. **Plain HTTP.** Check that nothing reaches an app over plain HTTP by name: every name must serve a valid certificate.
5. **Open branches.** Other branches that edit the same encrypted files will conflict. SOPS files cannot be merged
   by hand: merge or finish them first, or redo their edit on top of this change.

## Cutover

The new zone's settings, WAF rules, rate limit, DNSSEC, DMARC and SPF are already applied from this change. Until it
is merged, do not apply `cloudflare` from `master`: it would destroy them.

Run Terraform from the branch being merged, reviewing each plan.

1. `mailjet`: replaces the senders with ones for the new domain.
2. `cloudflare`: creates the DNS records, zone settings, WAF rules and DNSSEC of the new zone, moves the tunnel and
   Access applications to it, and lets the cert-manager and DDNS tokens edit both zones. Mail records leave the
   previous zone.
3. Merge. Wait for Argo CD to sync and for cert-manager to issue the certificates. The Authentik proxy ingresses
   keep the old names until step 5.
4. `adguard` and `tailscale`: local DNS and split DNS. Names on the previous domain stop resolving locally.
5. `authentik`: redirect URIs and brand. It connects to the new sign-in hostname, so steps 2 to 4 come first. SSO
   logins fail until it is applied.
6. `postgres`, `mariadb`, `coder`, `agentgateway`, `aws`: endpoints and URLs.
7. Ansible `unraid.yml` for the containers on the NAS.
8. Restart the apps so they read the new secrets, including the Authentik proxy in `longhorn-system`.

`mailjet` can fail with "A duplicate DNS already exists": apply it again. A full `aws` apply needs an Alexa session;
`-target=module.home_assistant` updates only the Lambda.

## After

- DNSSEC: check that the DS record is published (`dig +short DS <domain>`) and that a validating resolver returns
  the `ad` flag. With a registrar other than Cloudflare, add the DS record there.
- Mail: validate the new domain in Mailjet and send a test message.
- Run the DDNS jobs once so the dynamic records are current.
- Update URLs stored inside apps and clients: Home Assistant internal and external URL, the Alexa skill account
  link, mobile apps (Home Assistant, Vaultwarden, ntfy, Mealie, Firefly), Plex custom URL, Uptime Kuma monitors,
  webhooks, Git remotes on Forgejo, runner registrations and Coder workspaces (restart them).

## Rollback

Revert the merge, then apply the same Terraform modules from the reverted `master`. The previous zone still has its
records, settings and DNSSEC, so only the records replaced by the tunnel and the mail records are recreated.

## Decommissioning the previous domain

Once nothing uses it, in a separate change:

1. Remove the DS record at the previous domain's registrar and wait for its TTL to expire. Destroying a signed zone
   while the DS record is still published makes the domain fail to resolve.
2. Remove `zone_homelab`, `dns_zone_homelab`, `dns/zone-homelab.sops.yaml` and the `zones.0` secrets entry. Removing
   the entry shifts the list, so update every `zones.N` index, including the one in `tokens.tf`.
3. Apply `cloudflare` and review that only previous-zone resources are destroyed.
