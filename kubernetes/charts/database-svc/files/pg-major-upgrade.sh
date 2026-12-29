#!/bin/bash
# Upgrades a PostgreSQL data directory by exactly one major version, in place, using pg_upgrade --link.
#
# Runs as an init container from tianon/postgres-upgrade:<N-1>-to-<N> (it ships both sets of binaries),
# sharing the data volume with the official postgres image. That image keeps data in
# $ROOT/<major>/docker, which is what makes a link-mode upgrade on a single volume possible.
#
# Required env: TO_MAJOR, PG_SUPERUSER, INITDB_ARGS. PGBINOLD / PGBINNEW come from the image.
#
# Outcomes:
#   fresh volume, or already on TO_MAJOR  -> nothing to do, exit 0
#   data one major behind                 -> upgrade, exit 0
#   anything else                         -> refuse, exit 1 (the main container never starts)
set -euo pipefail

ROOT=/var/lib/postgresql
NEW_MAJOR="${TO_MAJOR:?TO_MAJOR is required}"
OLD_MAJOR=$((NEW_MAJOR - 1))
NEW_DIR="${ROOT}/${NEW_MAJOR}/docker"
OLD_DIR="${ROOT}/${OLD_MAJOR}/docker"
WORK_DIR="${ROOT}/${NEW_MAJOR}/docker.upgrading"
SUPERUSER="${PG_SUPERUSER:-postgres}"

log() { echo "[pg-major-upgrade] $*"; }
as_pg() { gosu postgres "$@"; }

# 1. Already on the target major: the only state in which NEW_DIR exists, because it is only ever
#    created by renaming a finished upgrade (or by the postgres image's own initdb on a fresh volume).
if [ -s "${NEW_DIR}/PG_VERSION" ]; then
  log "data directory is already PostgreSQL ${NEW_MAJOR}, nothing to do"
  exit 0
fi

# 2. Data in a layout this script does not manage. Refuse rather than let the postgres image
#    initialise an empty cluster next to it.
if [ -e "${ROOT}/PG_VERSION" ] || [ -e "${ROOT}/data/PG_VERSION" ]; then
  log "ERROR: found a pre-18 data layout under ${ROOT}; move it to <major>/docker first"
  exit 1
fi

# 3. No older cluster either: fresh volume, the postgres image will initdb.
if [ ! -s "${OLD_DIR}/PG_VERSION" ]; then
  for d in "${ROOT}"/[0-9]*/docker; do
    if [ -s "${d}/PG_VERSION" ]; then
      log "ERROR: found PostgreSQL $(cat "${d}/PG_VERSION") data in ${d}, but this job only upgrades ${OLD_MAJOR} -> ${NEW_MAJOR}"
      exit 1
    fi
  done
  log "no existing cluster, fresh volume"
  exit 0
fi

OLD_VERSION="$(cat "${OLD_DIR}/PG_VERSION")"
if [ "${OLD_VERSION}" != "${OLD_MAJOR}" ]; then
  log "ERROR: ${OLD_DIR} is PostgreSQL ${OLD_VERSION}, expected ${OLD_MAJOR}"
  exit 1
fi

log "upgrading PostgreSQL ${OLD_MAJOR} -> ${NEW_MAJOR}"

# pg_upgrade moves global/pg_control aside once it starts linking. If anything fails from then on,
# and the new cluster was never started, putting it back makes the old cluster usable again.
restore_old_cluster() {
  if [ -e "${OLD_DIR}/global/pg_control.old" ] && [ ! -e "${OLD_DIR}/global/pg_control" ]; then
    mv "${OLD_DIR}/global/pg_control.old" "${OLD_DIR}/global/pg_control"
    log "restored ${OLD_DIR}/global/pg_control, the old cluster is intact"
  fi
}
on_exit() {
  local rc=$?
  if [ "${rc}" -ne 0 ] && [ ! -e "${NEW_DIR}/PG_VERSION" ]; then restore_old_cluster; fi
  return "${rc}"
}
trap on_exit EXIT

# 4. pg_upgrade needs a cleanly stopped old cluster. After a crash, start and stop it once to replay WAL.
state="$(as_pg "${PGBINOLD}/pg_controldata" "${OLD_DIR}" | sed -n 's/^Database cluster state: *//p')"
if [ "${state}" != "shut down" ]; then
  log "old cluster state is '${state}', running crash recovery"
  as_pg "${PGBINOLD}/pg_ctl" -D "${OLD_DIR}" -w -t 600 \
    -o "-c listen_addresses='' -c unix_socket_directories=/tmp" start
  as_pg "${PGBINOLD}/pg_ctl" -D "${OLD_DIR}" -w -t 600 -m fast stop
fi

# 5. New cluster, initialised like the old one. Checksum setting must match; the rest comes from INITDB_ARGS.
if as_pg "${PGBINOLD}/pg_controldata" "${OLD_DIR}" | grep -Eq '^Data page checksum version: *0$'; then
  checksums="--no-data-checksums"
else
  checksums="--data-checksums"
fi

rm -rf "${WORK_DIR}"
mkdir -p "${WORK_DIR}"
chown postgres:postgres "${ROOT}/${NEW_MAJOR}" "${WORK_DIR}"
chmod 700 "${WORK_DIR}"
# shellcheck disable=SC2086  # INITDB_ARGS is intentionally word-split
as_pg "${PGBINNEW}/initdb" -D "${WORK_DIR}" -U "${SUPERUSER}" ${checksums} ${INITDB_ARGS:-} >/dev/null

# 6. Compatibility check first: it changes nothing, so a failure leaves the old cluster untouched.
upgrade() {
  (cd /tmp && as_pg "${PGBINNEW}/pg_upgrade" \
    -b "${PGBINOLD}" -B "${PGBINNEW}" -d "${OLD_DIR}" -D "${WORK_DIR}" -U "${SUPERUSER}" --link "$@")
}
log "checking compatibility"
if ! upgrade --check; then
  rm -rf "${WORK_DIR}"
  log "ERROR: pg_upgrade --check failed, nothing was changed"
  exit 1
fi

log "running pg_upgrade --link"
upgrade
# Commit: from here the new cluster is the real one.
mv "${WORK_DIR}" "${NEW_DIR}"
log "upgrade complete, ${NEW_DIR} is now the data directory"

# 7. pg_upgrade does not carry planner statistics over. Rebuild them now so the first queries are not
#    planned blind; best effort, autovacuum would catch up anyway.
if as_pg "${PGBINNEW}/pg_ctl" -D "${NEW_DIR}" -w -t 600 \
     -o "-c listen_addresses='' -c unix_socket_directories=/tmp" start; then
  as_pg "${PGBINNEW}/vacuumdb" -h /tmp -U "${SUPERUSER}" --all --analyze-in-stages --missing-stats-only \
    || log "WARN: vacuumdb failed, autovacuum will rebuild statistics"
  as_pg "${PGBINNEW}/pg_ctl" -D "${NEW_DIR}" -w -t 600 -m fast stop
else
  log "WARN: could not start the new cluster to analyse it, autovacuum will rebuild statistics"
fi
