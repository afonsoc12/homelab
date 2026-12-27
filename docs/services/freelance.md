# Freelance

Apps for running a freelance business.

---

## Invoicing

### <img src="https://cdn.jsdelivr.net/gh/selfhst/icons/png/invoiceshelf.png" class="svc-icon"> InvoiceShelf

<em><img src="https://cdn.simpleicons.org/k3s" style="height:1em;vertical-align:middle;margin-right:4px"> k3s-cluster · <code>freelance</code></em>

Self-hosted invoicing. Creates estimates, invoices and recurring invoices, and tracks payments and expenses.

Runs the 3.x pre-release, the first line with OIDC. Sign-in is through Authentik, for administrators only. The app has no setting to turn password sign-in off, so its web server refuses password sign-in and reset requests. It installs itself on first start, so there is no setup wizard and no default account. Company details are edited in the app.

[:octicons-book-16: Documentation](https://docs.invoiceshelf.com/) &nbsp;·&nbsp; [:octicons-file-code-16: values.sops.yaml](https://github.com/afonsoc12/homelab/blob/master/kubernetes/apps/freelance/invoiceshelf/values.sops.yaml)
