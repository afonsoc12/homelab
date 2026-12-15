#!/usr/bin/env bash
# workspace-tools: install the standard network and shell tools without root.
#
# The workspace runs as an unprivileged user with no sudo, so system packages cannot be installed. Instead this
# downloads the packages (and their dependencies) from Debian's own repository with apt, which verifies Debian's
# signatures, unpacks them under ~/.local/apt-user and puts small wrappers in ~/.local/bin. Nothing here needs, or
# gives, extra privileges. It is safe to run repeatedly: it does nothing unless the package list changed.
#
#   workspace-tools            install what is missing
#   workspace-tools --update   fetch current versions of everything
set -euo pipefail

PACKAGES=(bind9-dnsutils bind9-host iperf3 iputils-ping netcat-openbsd traceroute iproute2 jq socat whois
  ripgrep fd-find tmux tree zip unzip make shellcheck htop nano)

base="$HOME/.local/apt-user"
root="$base/root"
stamp="$base/installed"
want="$(printf '%s\n' "${PACKAGES[@]}" | sort | tr '\n' ' ')"

if [ "${1:-}" != "--update" ] && [ -f "$stamp" ] && [ "$(cat "$stamp")" = "$want" ]; then
  exit 0
fi

case "$(dpkg --print-architecture)" in
  arm64) triplet=aarch64-linux-gnu ;;
  *) triplet=x86_64-linux-gnu ;;
esac

work="$base/work"
rm -rf "$work" "$root"
mkdir -p "$work/state/lists/partial" "$work/cache/archives/partial" "$root" "$HOME/.local/bin"
cp /var/lib/dpkg/status "$work/status"

apt=(apt-get -q -o "Dir::State=$work/state" -o "Dir::State::status=$work/status" -o "Dir::Cache=$work/cache"
  -o Debug::NoLocking=1 -o APT::Sandbox::User=)
"${apt[@]}" update >/dev/null
# Debian's image cleanup hook prints a harmless "cannot remove /var/cache/apt/..." line here; drop only that.
"${apt[@]}" install -y --download-only --no-install-recommends "${PACKAGES[@]}" >/dev/null \
  2> >(grep -v 'cannot remove' >&2)

for deb in "$work"/cache/archives/*.deb; do
  dpkg -x "$deb" "$root"
done

# Wrappers for the programs of the packages asked for (not for their dependencies), so they find their libraries.
# A tool that already exists on the system is left alone.
for package in "${PACKAGES[@]}"; do
  # A package that is already part of the system image is not downloaded; its programs are already there.
  deb=$(ls "$work"/cache/archives/"${package}"_*.deb 2>/dev/null | head -1 || true)
  if [ -z "$deb" ]; then
    continue
  fi
  dpkg -c "$deb" | awk '{print $6}' | grep -E '^\./(usr/)?s?bin/[^/]+$' | while read -r entry; do
    real="$root/${entry#./}"
    name=$(basename "$entry")
    name=${name%.openbsd}
    name=${name%.db}
    if [ -e "/usr/bin/$name" ] || [ -e "/bin/$name" ]; then continue; fi
    printf '#!/bin/sh\nexport LD_LIBRARY_PATH="%s/usr/lib/%s:%s/lib/%s${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"\nexec "%s" "$@"\n' \
      "$root" "$triplet" "$root" "$triplet" "$real" > "$HOME/.local/bin/$name"
    chmod +x "$HOME/.local/bin/$name"
    if [ "$name" = fdfind ] && [ ! -e /usr/bin/fd ]; then cp "$HOME/.local/bin/fdfind" "$HOME/.local/bin/fd"; fi
  done
done

rm -rf "$work"
printf '%s' "$want" > "$stamp"
echo "workspace-tools: installed ${PACKAGES[*]}"
