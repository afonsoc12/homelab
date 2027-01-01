"""The Unraid textfile metrics script, run against sample emhttpd state files."""

import os
from pathlib import Path
import subprocess
import tempfile
import unittest

SCRIPT = Path(__file__).parents[4] / "docker/hoarder/monitoring/metrics/unraid-metrics.sh"

VAR_INI = """mdState="STARTED"
mdNumDisabled="2"
mdNumInvalid="1"
mdNumMissing="0"
mdResync="1000"
mdResyncPos="250"
sbSyncErrs="3"
sbSynced="1700000000"
sbSynced2="0"
sbSyncExit="0"
"""

DISKS_INI = """["parity"]
name="parity"
device="sdb"
id="SAMPLE_PARITY"
type="Parity"
status="DISK_OK"
temp="34"
numErrors="0"
spundown="0"
["parity2"]
name="parity2"
device=""
id=""
type="Parity"
status="DISK_NP_DSBL"
temp="*"
["disk1"]
name="disk1"
device="sdc"
id="SAMPLE_DATA"
type="Data"
status="DISK_OK"
temp="*"
numErrors="2"
spundown="1"
fsSize="1000"
fsFree="400"
["disk2"]
name="disk2"
device=""
id=""
idSb="SAMPLE_MISSING"
type="Data"
status="DISK_NP_DSBL"
temp="*"
["flash"]
name="flash"
type="Flash"
status="DISK_OK"
temp="*"
"""


class UnraidMetricsTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.dir = Path(self.tmp.name)
        (self.dir / "var.ini").write_text(VAR_INI)
        (self.dir / "disks.ini").write_text(DISKS_INI)

    def run_script(self):
        env = {**os.environ, "EMHTTP_DIR": str(self.dir), "OUT_DIR": str(self.dir)}
        return subprocess.run(["sh", str(SCRIPT), "--once"], env=env, capture_output=True, text=True)

    def test_array_parity_and_disks(self):
        self.assertEqual(self.run_script().returncode, 0)
        lines = (self.dir / "unraid.prom").read_text().splitlines()
        for expected in [
            "unraid_array_started 1",
            "unraid_array_disabled_disks 1",  # the empty parity2 slot is not counted
            "unraid_array_invalid_disks 0",
            "unraid_parity_running 1",
            "unraid_parity_progress_ratio 0.2500",
            "unraid_parity_sync_errors 3",
            'unraid_disk_ok{disk="parity"} 1',
            'unraid_disk_ok{disk="disk2"} 0',
            'unraid_disk_errors{disk="disk1"} 2',
            'unraid_disk_spundown{disk="disk1"} 1',
            'unraid_disk_temperature_celsius{disk="parity"} 34',
            'unraid_disk_filesystem_free_bytes{disk="disk1"} 409600',
        ]:
            self.assertIn(expected, lines)
        text = "\n".join(lines)
        self.assertNotIn('unraid_disk_temperature_celsius{disk="disk1"}', text)
        self.assertNotIn("parity2", text)
        self.assertNotIn("flash", text)
        # Each metric has exactly one HELP line, as the textfile collector requires.
        helps = [line.split()[2] for line in lines if line.startswith("# HELP")]
        self.assertEqual(len(helps), len(set(helps)))

    def test_missing_state_removes_old_metrics(self):
        self.run_script()
        (self.dir / "disks.ini").unlink()
        self.assertNotEqual(self.run_script().returncode, 0)
        self.assertFalse((self.dir / "unraid.prom").exists())


if __name__ == "__main__":
    unittest.main()
