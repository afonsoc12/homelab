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
# The id files have no trailing newline: read each one separately, never `cat a b`.
for f in "$layerdb"/mounts/*/mount-id "$layerdb"/mounts/*/init-id "$layerdb"/sha256/*/cache-id; do
  [ -f "$f" ] && { cat "$f"; echo; }
done | sed 's/-init$//' | grep -v '^$' | sort -u > "$referenced"

# Refuse unless every container's writable layer is referenced and still exists;
# otherwise Docker's metadata is not what this script expects.
containers=$(docker ps -aq | wc -l)
mounts=$(find "$layerdb/mounts" -mindepth 1 -maxdepth 1 -type d | wc -l)
[ "$containers" -eq "$mounts" ] || { echo "containers=$containers but layer mounts=$mounts, refusing" >&2; exit 1; }
for f in "$layerdb"/mounts/*/mount-id; do
  [ -d "$subvolumes/$(cat "$f")" ] || { echo "container layer $(cat "$f") missing, refusing" >&2; exit 1; }
done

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
