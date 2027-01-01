#!/bin/sh
# Writes Unraid array and disk state for the node-exporter textfile collector.
# Only reads var.ini and disks.ini, which emhttpd keeps in RAM: no disk is ever accessed, so
# spun-down disks stay asleep. Metrics whose source field is missing are not written.
# Usage: unraid-metrics.sh [--once]
EMHTTP_DIR="${EMHTTP_DIR:-/emhttp}"
OUT_DIR="${OUT_DIR:-/textfile}"
INTERVAL="${INTERVAL:-60}"

generate() {
  awk -v now="$(date +%s)" '
    function unquote(s) { gsub(/\r/, "", s); sub(/^"/, "", s); sub(/"$/, "", s); return s }
    function esc(s) { gsub(/\\/, "\\\\", s); gsub(/"/, "\\\"", s); return s }
    function isnum(s) { return s ~ /^-?[0-9]+$/ }
    function help(name, text) { printf "# HELP %s %s\n# TYPE %s gauge\n", name, text, name }
    function gauge(name, text, value) { if (isnum(value)) { help(name, text); printf "%s %s\n", name, value } }
    function series(name, text, values,    i, n) {
      n = 0
      for (i = 1; i <= disks; i++) if (values[i] != "") {
        if (!n++) help(name, text)
        printf "%s{disk=\"%s\"} %s\n", name, esc(disk[i]), values[i]
      }
    }
    function flush_disk() {
      if (section == "") return
      # Flash is not part of the array; empty slots have no disk assigned.
      if (d["name"] != "flash" && d["type"] != "Flash" &&
          !(d["status"] ~ /^DISK_NP/ && d["id"] == "" && d["idSb"] == "")) {
        disks++
        disk[disks] = (d["name"] != "" ? d["name"] : section)
        dtype[disks] = d["type"]; device[disks] = d["device"]; status[disks] = d["status"]
        ok[disks] = (d["status"] == "DISK_OK" ? 1 : 0)
        errors[disks] = isnum(d["numErrors"]) ? d["numErrors"] : ""
        spun[disks] = isnum(d["spundown"]) ? d["spundown"] : ""
        temp[disks] = isnum(d["temp"]) ? d["temp"] : ""
        size[disks] = isnum(d["fsSize"]) && d["fsSize"] > 0 ? sprintf("%.0f", d["fsSize"] * 1024) : ""
        free[disks] = isnum(d["fsFree"]) && size[disks] != "" ? sprintf("%.0f", d["fsFree"] * 1024) : ""
      }
      # Unraid counts a never assigned parity slot as one disabled and one invalid disk.
      else if (d["type"] == "Parity" && d["status"] == "DISK_NP_DSBL" && d["id"] == "" && d["idSb"] == "")
        empty_parity++
      split("", d)
    }
    function assigned(count) { return isnum(count) && count >= empty_parity ? count - empty_parity : count }
    FNR == 1 { file++ }
    {
      eq = index($0, "=")
      if (file == 1) {                      # var.ini: key="value"
        if (eq) v[substr($0, 1, eq - 1)] = unquote(substr($0, eq + 1))
      } else if ($0 ~ /^\[/) {              # disks.ini: ["disk1"]
        flush_disk(); section = $0; gsub(/[]["\r]/, "", section)
      } else if (eq) {
        d[substr($0, 1, eq - 1)] = unquote(substr($0, eq + 1))
      }
    }
    END {
      flush_disk()
      if (v["mdState"] != "") {
        help("unraid_array_started", "1 when the array is started.")
        printf "unraid_array_started %d\n", (v["mdState"] == "STARTED")
        help("unraid_array_state_info", "Array state reported by Unraid.")
        printf "unraid_array_state_info{state=\"%s\"} 1\n", esc(v["mdState"])
      }
      gauge("unraid_array_disabled_disks", "Disabled disks.", assigned(v["mdNumDisabled"]))
      gauge("unraid_array_invalid_disks", "Invalid disks.", assigned(v["mdNumInvalid"]))
      gauge("unraid_array_missing_disks", "Missing disks.", v["mdNumMissing"])
      if (isnum(v["mdResync"])) {
        help("unraid_parity_running", "1 while a parity check, sync or rebuild is running.")
        printf "unraid_parity_running %d\n", (v["mdResync"] > 0)
        help("unraid_parity_progress_ratio", "Progress of the running parity operation, 0 when idle.")
        printf "unraid_parity_progress_ratio %.4f\n", (v["mdResync"] > 0 ? v["mdResyncPos"] / v["mdResync"] : 0)
      }
      gauge("unraid_parity_sync_errors", "Errors found by the running or last parity operation.", v["sbSyncErrs"])
      gauge("unraid_parity_last_start_timestamp_seconds", "Start of the last parity operation.", v["sbSynced"])
      gauge("unraid_parity_last_end_timestamp_seconds", "End of the last parity operation, 0 while running.", v["sbSynced2"])
      gauge("unraid_parity_last_exit_code", "0 when the last parity operation completed.", v["sbSyncExit"])
      if (disks) {
        help("unraid_disk_info", "Assigned disks.")
        for (i = 1; i <= disks; i++)
          printf "unraid_disk_info{disk=\"%s\",type=\"%s\",device=\"%s\",status=\"%s\"} 1\n",
            esc(disk[i]), esc(dtype[i]), esc(device[i]), esc(status[i])
      }
      series("unraid_disk_ok", "1 when Unraid reports the disk as DISK_OK.", ok)
      series("unraid_disk_errors", "Read and write errors counted by Unraid.", errors)
      series("unraid_disk_spundown", "1 when the disk is spun down.", spun)
      series("unraid_disk_temperature_celsius", "Disk temperature, absent while spun down.", temp)
      series("unraid_disk_filesystem_size_bytes", "Filesystem size.", size)
      series("unraid_disk_filesystem_free_bytes", "Filesystem free space.", free)
      help("unraid_metrics_last_success_timestamp_seconds", "Last time these metrics were written.")
      printf "unraid_metrics_last_success_timestamp_seconds %s\n", now
    }
  ' "$EMHTTP_DIR/var.ini" "$EMHTTP_DIR/disks.ini"
}

write_metrics() {
  tmp="$OUT_DIR/.unraid.prom.tmp"
  # Remove stale values if the state files disappear, instead of reporting them forever.
  if [ -r "$EMHTTP_DIR/var.ini" ] && [ -r "$EMHTTP_DIR/disks.ini" ] && generate >"$tmp"; then
    chmod 0644 "$tmp" && mv "$tmp" "$OUT_DIR/unraid.prom"
  else
    echo "cannot read Unraid state in $EMHTTP_DIR" >&2
    rm -f "$tmp" "$OUT_DIR/unraid.prom"
    return 1
  fi
}

if [ "$1" = "--once" ]; then
  write_metrics
  exit
fi
trap 'exit 0' TERM INT
while :; do
  write_metrics
  sleep "$INTERVAL" &
  wait $!
done
