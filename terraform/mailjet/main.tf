# Mailjet only: its senders, the key the apps send with, and the DNS values it expects, published as outputs. The records
# themselves are created by the cloudflare module, which reads them from here.
#
# The account allows two API keys. The primary one is for Terraform only (secrets.sops.yaml) and never goes into an app.
# The other, `emails`, is what every app sends with. Neither is managed here: no maintained provider can import an API key.
data "sops_file" "secrets" {
  source_file = "secrets.sops.yaml"
  input_type  = "yaml"
}

provider "sops" {}

provider "mailjet" {
  api_key_public  = data.sops_file.secrets.data["api_key"]
  api_key_private = data.sops_file.secrets.data["secret_key"]
}

# The key the apps send with, read with the primary key so that nobody copies it by hand. Asked for by ID, so that the
# primary key's own secret never lands in the state.
data "http" "sending_key" {
  url = "https://api.mailjet.com/v3/REST/apikey/${data.sops_file.secrets.data["emails_key_id"]}"
  request_headers = {
    Authorization = "Basic ${base64encode("${data.sops_file.secrets.data["api_key"]}:${data.sops_file.secrets.data["secret_key"]}")}"
  }

  lifecycle {
    postcondition {
      condition     = self.status_code == 200 && try(jsondecode(self.response_body).Data[0].Name, "") == "emails"
      error_message = "Mailjet did not return the emails API key."
    }
  }
}

locals {
  domain  = data.sops_file.secrets.data["domain"]
  sending = sensitive(jsondecode(data.http.sending_key.response_body).Data[0])
}

# Senders belong to the key that made them, so the sending key's sender is managed with that key.
provider "mailjet" {
  alias           = "sending"
  api_key_public  = local.sending.APIKey
  api_key_private = local.sending.SecretKey
}
