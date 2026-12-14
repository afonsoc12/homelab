# MCP servers behind the gateway, stored in its database. Sign-in for MCP stays
# in the gateway's YAML so a missing database entry can never open it up.
locals {
  mcp_targets = {
    homeassistant = {
      mcp = { host = data.sops_file.secrets.data["homeassistant_mcp_url"] }
    }
    grafana = {
      mcp = { host = "http://grafana-mcp.monitoring.svc.cluster.local:8000/mcp" }
      # Forward the caller's token so Grafana applies their own role
      policies = { backendAuth = { passthrough = {} } }
    }
    "node-red" = {
      mcp = { host = "http://node-red.automation.svc.cluster.local:1880/mcp/nodered" }
      # Node-RED checks the caller's Authentik token itself
      policies = { backendAuth = { passthrough = {} } }
    }
  }
}

resource "restful_resource" "mcp_target" {
  # The names are not secret; the URLs inside are.
  for_each = toset(["homeassistant", "grafana", "node-red"])

  path          = "/api/config/resources/mcp.target"
  create_method = "PUT"
  update_method = "PUT"
  update_path   = "/api/config/resources/mcp.target"
  delete_path   = "/api/config/resources/mcp.target/${each.key}"

  # The API takes and returns lists; pick this server's entry for drift checks
  read_path              = "/api/config/resources/mcp.target"
  read_selector          = "resources.#(id==\"${each.key}\")"
  read_response_template = "{\"resources\":[{\"value\":$(body.value)}]}"

  body = {
    resources = [{ value = merge({ name = each.key }, local.mcp_targets[each.key]) }]
  }
}
