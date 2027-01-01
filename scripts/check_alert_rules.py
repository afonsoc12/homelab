"""Check every Prometheus rule in the repository with promtool and run the unit tests.

Rules live in kubernetes/charts/prometheus-resources/rules, in the values of some apps and in the
database-svc chart. Needs promtool (PROMTOOL or PATH), helm and PyYAML. No SOPS key: rule
expressions are plaintext.
"""

import os
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

import yaml

ROOT = Path(__file__).resolve().parent.parent
CHART = ROOT / "kubernetes/charts/prometheus-resources"
APPS = ROOT / "kubernetes/apps"
PROMTOOL = os.environ.get("PROMTOOL", "promtool")


def value_groups():
    """Rule groups set in app values (prometheusRule.groups)."""
    for path in sorted(APPS.glob("*/*/values*.yaml")):
        values = yaml.safe_load(path.read_text()) or {}
        rule = values.get("prometheusRule") or {}
        if rule.get("enabled") and rule.get("groups"):
            yield path.parent.name, rule["groups"]


def backup_groups():
    """Rules of the database-svc backup jobs, rendered with placeholder names."""
    out = subprocess.run(
        ["helm", "template", "mariadb", str(ROOT / "kubernetes/charts/database-svc"), "-n", "databases",
         "--set", "backup.enabled=true", "--set", "backup.prometheusRule.enabled=true",
         "--set", "image.repository=x", "--set", "image.tag=x",
         "--set-json", 'volumeClaimTemplates=[{"name":"data","accessModes":["ReadWriteOnce"],"storage":"1Gi"}]',
         "--show-only", "templates/prometheusrule-backup.yaml"],
        check=True, capture_output=True, text=True,
    ).stdout
    return yaml.safe_load(out)["spec"]["groups"]


def main():
    with tempfile.TemporaryDirectory() as tmp:
        build = Path(tmp)
        for path in sorted((CHART / "rules").glob("*.yaml")):
            shutil.copy(path, build / f"{path.stem}.rules.yaml")
        for name, groups in [*value_groups(), ("database-backup", backup_groups())]:
            (build / f"{name}.rules.yaml").write_text(yaml.safe_dump({"groups": groups}, width=1000))

        errors = []
        critical = set()
        for path in sorted(build.glob("*.rules.yaml")):
            for group in yaml.safe_load(path.read_text())["groups"]:
                for rule in group["rules"]:
                    if "alert" not in rule:
                        continue
                    if not rule.get("labels", {}).get("severity"):
                        errors.append(f"{rule['alert']}: no severity")
                    elif rule["labels"]["severity"] == "critical":
                        critical.add(rule["alert"])
                    if not rule.get("annotations", {}).get("summary"):
                        errors.append(f"{rule['alert']}: no summary")

        tested = {"fires": set(), "stays quiet": set()}
        for path in sorted((CHART / "tests").glob("*.test.yaml")):
            shutil.copy(path, build / path.name)
            for test in yaml.safe_load(path.read_text())["tests"]:
                alert, _, kind = test["name"].partition(" ")
                if kind in tested:
                    tested[kind].add(alert)
        for kind, alerts in tested.items():
            errors += [f"{alert}: critical without a test that {kind}" for alert in sorted(critical - alerts)]

        for command in (["check", "rules", *sorted(p.name for p in build.glob("*.rules.yaml"))],
                        ["test", "rules", *sorted(p.name for p in build.glob("*.test.yaml"))]):
            if subprocess.run([PROMTOOL, *command], cwd=build).returncode:
                errors.append(f"promtool {command[0]} rules failed")

    for error in errors:
        print(error, file=sys.stderr)
    print(f"Alert rules: {len(critical)} critical, {len(errors)} errors")
    return 1 if errors else 0


if __name__ == "__main__":
    sys.exit(main())
