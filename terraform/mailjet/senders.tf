# Every address on the domain may send, so no other sender is needed. One for each of the two keys: senders belong to the
# key that made them.
resource "mailjet_sender" "account" {
  email             = "*@${local.domain}"
  email_type        = "unknown"
  is_default_sender = false
  name              = local.domain

  # The provider reads a false flag back as nothing, which would otherwise show an update on every plan.
  lifecycle {
    ignore_changes = [is_default_sender]
  }
}

resource "mailjet_sender" "sending" {
  provider = mailjet.sending

  email             = "*@${local.domain}"
  email_type        = "unknown"
  is_default_sender = false
  name              = ""

  lifecycle {
    ignore_changes = [is_default_sender]
  }
}

# What the domain's DNS must hold for Mailjet to sign and accept the mail.
data "mailjet_dns" "domain" {
  dns_id = mailjet_sender.account.dns_id
}
