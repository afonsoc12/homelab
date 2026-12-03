# The invitee enters their own name during enrollment. Invitations carry no
# profile data. Account settings keep a separate editable name field.
resource "authentik_stage_prompt_field" "invitation_name" {
  name                     = "Homelab - Invitation Name"
  field_key                = "name"
  label                    = "Full name"
  type                     = "text"
  order                    = 201
  required                 = true
  initial_value            = ""
  initial_value_expression = false
  placeholder              = "First and last name"
  placeholder_expression   = false
  sub_text                 = ""
}
