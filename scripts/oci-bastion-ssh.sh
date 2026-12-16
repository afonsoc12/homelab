#!/usr/bin/env bash
# Break-glass SSH to the OCI node through the OCI Bastion (port-forwarding session).
#
# Contains no secrets and no addresses: everything comes from the environment or `terraform output`.
# The OCI CLI must already be configured (OCI_CLI_CONFIG_FILE or ~/.oci/config) and your SSH key pair
# must exist. Works whether or not Tailscale is up; the host firewall only has to allow SSH from the
# subnet (see docs/runbooks/host-firewall.md).
#
#   export BASTION_ID=$(cd terraform/oci && terraform output -raw bastion_id)
#   export TARGET_IP=$(cd terraform/oci && terraform output -raw instance_private_ip)
#   scripts/oci-bastion-ssh.sh test          # create a session, open the tunnel, prove the SSH banner, clean up
#   scripts/oci-bastion-ssh.sh ssh           # create a session and open an interactive shell on the node
#   scripts/oci-bastion-ssh.sh tunnel        # create a session and keep the tunnel open on LOCAL_PORT
#   scripts/oci-bastion-ssh.sh status        # list this bastion's sessions
#
# Environment (defaults in brackets):
#   BASTION_ID       bastion OCID (required except for `status` with --all)
#   TARGET_IP        node private address (required)
#   SSH_USER         login user on the node [ubuntu]
#   SSH_PUBLIC_KEY   public key registered with the session [~/.ssh/id_ed25519.pub]
#   SSH_PRIVATE_KEY  matching private key [SSH_PUBLIC_KEY without .pub]
#   SESSION_TTL      seconds the session lives, max 10800 [3600]
#   LOCAL_PORT       local end of the tunnel [2222]
#   BASTION_SETTLE   seconds to wait after the session turns ACTIVE; the bastion host accepts the key a
#                    little later, and connecting sooner fails with "Permission denied (publickey)" [30]
set -euo pipefail
export SUPPRESS_LABEL_WARNING=True

SSH_USER="${SSH_USER:-ubuntu}"
SSH_PUBLIC_KEY="${SSH_PUBLIC_KEY:-$HOME/.ssh/id_ed25519.pub}"
SSH_PRIVATE_KEY="${SSH_PRIVATE_KEY:-${SSH_PUBLIC_KEY%.pub}}"
SESSION_TTL="${SESSION_TTL:-3600}"
LOCAL_PORT="${LOCAL_PORT:-2222}"
cmd="${1:-test}"

die() { echo "oci-bastion-ssh: $*" >&2; exit 1; }
need() { command -v "$1" >/dev/null || die "$1 is required"; }
need oci; need ssh; need python3

[ -n "${BASTION_ID:-}" ] || die "set BASTION_ID (terraform output -raw bastion_id in terraform/oci)"

session_id=""
tunnel_pid=""
cleanup() {
  [ -n "$tunnel_pid" ] && kill "$tunnel_pid" 2>/dev/null || true
  if [ -n "$session_id" ]; then
    oci bastion session delete --session-id "$session_id" --force >/dev/null 2>&1 || true
  fi
}

jfield() { python3 -c 'import json,sys; d=json.load(sys.stdin)["data"]; print(eval(sys.argv[1], {"d": d}))' "$1"; }

create_session() {
  [ -n "${TARGET_IP:-}" ] || die "set TARGET_IP (terraform output -raw instance_private_ip in terraform/oci)"
  [ -r "$SSH_PUBLIC_KEY" ] || die "cannot read SSH_PUBLIC_KEY ($SSH_PUBLIC_KEY)"
  [ -r "$SSH_PRIVATE_KEY" ] || die "cannot read SSH_PRIVATE_KEY ($SSH_PRIVATE_KEY)"
  echo "Creating a port-forwarding session (ttl ${SESSION_TTL}s)..." >&2
  local out
  out="$(oci bastion session create-port-forwarding \
    --bastion-id "$BASTION_ID" \
    --display-name "break-glass-$(date +%Y%m%d-%H%M%S)" \
    --key-type PUB --ssh-public-key-file "$SSH_PUBLIC_KEY" \
    --target-private-ip "$TARGET_IP" --target-port 22 \
    --session-ttl "$SESSION_TTL" \
    --wait-for-state SUCCEEDED --max-wait-seconds 300)"
  # With --wait-for-state the CLI returns the work request; the created session is its resource.
  session_id="$(printf '%s' "$out" | python3 -c '
import json, sys
data = json.load(sys.stdin)["data"]
res = data.get("resources") or []
print(res[0]["identifier"] if res else data["id"])')"
  [ -n "$session_id" ] || die "could not read the session id from the create response"
  local state
  for _ in $(seq 1 30); do
    state="$(oci bastion session get --session-id "$session_id" | jfield 'd["lifecycle-state"]')"
    [ "$state" = "ACTIVE" ] && break
    sleep 2
  done
  [ "${state:-}" = "ACTIVE" ] || die "session is $state, not ACTIVE"
  echo "Session is ACTIVE; waiting ${BASTION_SETTLE:-30}s for the bastion to accept the key..." >&2
  sleep "${BASTION_SETTLE:-30}"
}

open_tunnel() {
  local cmdline user
  # The session carries the exact command, e.g. ssh -i <privateKey> -N -L <localPort>:<ip>:22 -p 22 <session>@<host>
  cmdline="$(oci bastion session get --session-id "$session_id" | jfield 'd["ssh-metadata"]["command"]')"
  user="$(printf '%s' "$cmdline" | grep -oE '[^ ]+@[^ ]+' | tail -1)"
  [ -n "$user" ] || die "could not read the bastion endpoint from the session"
  ssh -i "$SSH_PRIVATE_KEY" -N -L "${LOCAL_PORT}:${TARGET_IP}:22" -p 22 \
    -o IdentitiesOnly=yes -o StrictHostKeyChecking=accept-new -o ExitOnForwardFailure=yes \
    -o ServerAliveInterval=30 "$user" &
  tunnel_pid=$!
  for _ in $(seq 1 30); do
    if python3 - "$LOCAL_PORT" <<'PY'; then return 0; fi
import socket, sys
s = socket.socket(); s.settimeout(1)
try:
    s.connect(("127.0.0.1", int(sys.argv[1])))
except OSError:
    sys.exit(1)
PY
    sleep 1
  done
  die "the tunnel did not come up on 127.0.0.1:$LOCAL_PORT"
}

node_ssh() {
  ssh -i "$SSH_PRIVATE_KEY" -p "$LOCAL_PORT" -o IdentitiesOnly=yes \
    -o HostKeyAlias=k3s-oci-m3-bastion -o StrictHostKeyChecking=accept-new "$SSH_USER@127.0.0.1" "$@"
}

case "$cmd" in
  status)
    oci bastion session list --bastion-id "$BASTION_ID" --all \
      --query 'data[*].{name:"display-name",state:"lifecycle-state",created:"time-created"}' --output table
    ;;
  test)
    trap cleanup EXIT
    create_session
    open_tunnel
    echo "Tunnel is up; asking the node for its identity over SSH..." >&2
    # shellcheck disable=SC2016  # expanded on the node, not here
    node_ssh -o BatchMode=yes 'echo "bastion path OK on $(hostname) as $(whoami)"'
    ;;
  ssh)
    trap cleanup EXIT
    create_session
    open_tunnel
    node_ssh
    ;;
  tunnel)
    trap cleanup EXIT
    create_session
    open_tunnel
    echo "Tunnel open: ssh -i $SSH_PRIVATE_KEY -p $LOCAL_PORT $SSH_USER@127.0.0.1   (Ctrl-C to close and delete the session)" >&2
    wait "$tunnel_pid"
    ;;
  *)
    die "unknown command '$cmd' (test | ssh | tunnel | status)"
    ;;
esac
