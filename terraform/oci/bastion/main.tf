# Break-glass SSH path to the node: a port-forwarding session through the OCI Bastion service reaches
# the node's private address on port 22 from inside the VCN, so SSH never has to be open to the internet
# and does not depend on Tailscale. Port-forwarding sessions need no Oracle Cloud Agent plugin.
# Sessions are created on demand (scripts/oci-bastion-ssh.sh); nothing here opens a session.
resource "oci_bastion_bastion" "main" {
  compartment_id               = var.compartment_id
  bastion_type                 = "STANDARD"
  target_subnet_id             = var.subnet_id
  name                         = "homelab-break-glass"
  client_cidr_block_allow_list = var.client_cidr_allow_list
  max_session_ttl_in_seconds   = var.max_session_ttl_in_seconds
}
