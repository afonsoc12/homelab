#!/bin/bash
# Deletes btrfs subvolumes under Docker's btrfs storage driver that no image
# layer or container references. Docker on Unraid leaks these (interrupted
# pulls, recreated containers), slowly filling the fixed-size docker.img.
# Usage: btrfs-orphans.sh <docker root> <min age in minutes>
set -euo pipefail

root="$1"
min_age="$2"
subvolumes="$root/btrfs/subvolumes"
layerdb="$root/image/btrfs/layerdb"
[ -d "$subvolumes" ] && [ -d "$layerdb" ] || { echo "deleted=0"; exit 0; }

referenced=$(mktemp)
trap 'rm -f "$referenced"' EXIT
{
  cat "$layerdb"/mounts/*/mount-id "$layerdb"/mounts/*/init-id 2>/dev/null || true
  for f in "$layerdb"/sha256/*/cache-id; do cat "$f"; echo; done
} | sed 's/-init$//' | grep -v '^$' | sort -u > "$referenced"

# Without references Docker's metadata is unreadable: never delete everything.
[ -s "$referenced" ] || { echo "no layer references found, refusing" >&2; exit 1; }

deleted=0
cutoff=$(( $(date +%s) - min_age * 60 ))
for path in "$subvolumes"/*; do
  id=$(basename "$path"); id="${id%-init}"
  grep -qxF "$id" "$referenced" && continue
  # Skip recent subvolumes: a pull in progress has not registered its layers yet.
  [ "$(stat -c %Y "$path")" -lt "$cutoff" ] || continue
  btrfs subvolume delete "$path" > /dev/null
  deleted=$((deleted + 1))
done
# Subvolume deletion is asynchronous; wait so the freed space is visible.
[ "$deleted" -eq 0 ] || timeout 600 btrfs subvolume sync "$root" > /dev/null || true
echo "deleted=$deleted"
