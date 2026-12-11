resource "pagerduty_user" "owner" {
  name        = data.sops_file.secrets.data["user.name"]
  email       = data.sops_file.secrets.data["user.email"]
  role        = "owner"
  time_zone   = "Europe/London"
  color       = "purple"
  description = ""

  lifecycle {
    prevent_destroy = true
  }
}

resource "pagerduty_user_contact_method" "email" {
  user_id          = pagerduty_user.owner.id
  type             = "email_contact_method"
  label            = "Other"
  address          = data.sops_file.secrets.data["contact.email"]
  send_short_email = false
}

resource "pagerduty_user_contact_method" "phone" {
  user_id      = pagerduty_user.owner.id
  type         = "phone_contact_method"
  label        = "Other"
  country_code = 44
  address      = data.sops_file.secrets.data["contact.phone"]
}

resource "pagerduty_user_contact_method" "sms" {
  user_id      = pagerduty_user.owner.id
  type         = "sms_contact_method"
  label        = "Other"
  country_code = 44
  address      = data.sops_file.secrets.data["contact.sms"]
}

# The PagerDuty mobile app registers this and owns its device token
resource "pagerduty_user_contact_method" "push" {
  user_id     = pagerduty_user.owner.id
  type        = "push_notification_contact_method"
  device_type = "ios"
  label       = "iPhone"
  address     = data.sops_file.secrets.data["contact.push_iphone"]

  lifecycle {
    prevent_destroy = true
    ignore_changes  = [address]
  }
}

resource "pagerduty_user_notification_rule" "email_low" {
  user_id                = pagerduty_user.owner.id
  start_delay_in_minutes = 0
  urgency                = "low"

  contact_method {
    type = "email_contact_method"
    id   = pagerduty_user_contact_method.email.id
  }
}

resource "pagerduty_user_notification_rule" "push_high" {
  user_id                = pagerduty_user.owner.id
  start_delay_in_minutes = 0
  urgency                = "high"

  contact_method {
    type = "push_notification_contact_method"
    id   = pagerduty_user_contact_method.push.id
  }
}

resource "pagerduty_user_notification_rule" "phone_high" {
  user_id                = pagerduty_user.owner.id
  start_delay_in_minutes = 15
  urgency                = "high"

  contact_method {
    type = "phone_contact_method"
    id   = pagerduty_user_contact_method.phone.id
  }
}
