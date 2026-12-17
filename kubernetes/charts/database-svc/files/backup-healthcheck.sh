#!/bin/bash
# Runs the db-backup job and reports it to Healthchecks.io:
#   /start before, then the exit code after, with the error lines as the body.
# The job exits with the backup's own exit code, so Kubernetes sees the failure too.
set -u

HC_URL="${HC_BASE:-https://hc-ping.com}/${HC_PING_KEY}/${HC_SLUG}"
LOG=/tmp/backup.log

# A failed ping must never fail or hide the backup itself.
ping_hc() {
  suffix="$1"
  body="$2"
  printf '%s' "${body}" | head -c 90000 | curl -fsS -m 15 --retry 3 --retry-delay 2 \
    -o /dev/null --data-binary @- "${HC_URL}${suffix}" \
    || echo "WARN: Healthchecks.io ping '${suffix}' failed (ignored)" >&2
}

ping_hc /start "backup started on $(hostname)"

/usr/local/bin/backup-now 2>&1 | tee "${LOG}"
rc=${PIPESTATUS[0]}

if [ "${rc}" -eq 0 ]; then
  ping_hc "" "backup finished: $(sed -E 's/\x1b\[[0-9;]*m//g' "${LOG}" | grep -c 'status=complete') backup(s) completed"
else
  reason=$(sed -E 's/\x1b\[[0-9;]*m//g' "${LOG}" | grep -E 'ERROR|failed' | tail -n 15 | cut -c1-600)
  [ -n "${reason}" ] || reason=$(sed -E 's/\x1b\[[0-9;]*m//g' "${LOG}" | tail -n 15 | cut -c1-600)
  [ -n "${reason}" ] || reason="no output (backup-now missing or crashed)"
  ping_hc "/${rc}" "backup-now exited with ${rc}:
${reason}"
fi

exit "${rc}"
