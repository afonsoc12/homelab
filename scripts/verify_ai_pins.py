"""Verify that every model the AI namespace downloads is pinned and matches Hugging Face.

Offline (default, used on every pull request):
  - each model in a models.txt has a 64-hex SHA256 and an https huggingface.co URL pinned to a commit hash

Online (--online, needs network):
  - each model SHA256 matches the hash Hugging Face publishes for that commit
Container images are not checked here. Nothing is changed: a mismatch is printed and the exit code is 1.
"""

import argparse
from pathlib import Path
import json
import re
import sys
from urllib.parse import urlparse
from urllib.request import urlopen

import yaml

ROOT = Path(__file__).resolve().parents[1]
APPS = ROOT / "kubernetes/apps/ai"
SHA256 = re.compile(r"^[0-9a-f]{64}$")
COMMIT = re.compile(r"^[0-9a-f]{40}$")
HF_URL = re.compile(r"^/(?P<repo>[^/]+/[^/]+)/resolve/(?P<rev>[^/]+)/(?P<file>.+)$")


def models(values):
    text = ((values.get("configmap") or {}).get("data") or {}).get("models.txt", "")
    for line in text.splitlines():
        line = line.strip()
        if line and not line.startswith("#"):
            yield line.split()


def hf_sha256(repo, rev, file):
    with urlopen(f"https://huggingface.co/api/models/{repo}/revision/{rev}?blobs=true", timeout=60) as r:
        info = json.load(r)
    for sibling in info.get("siblings", []):
        if sibling["rfilename"] == file:
            return (sibling.get("lfs") or {}).get("sha256")
    return None


def main():
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--online", action="store_true", help="also compare against Hugging Face")
    online = parser.parse_args().online

    errors, checks = [], 0
    for path in sorted([*APPS.glob("*/values.yaml"), *APPS.glob("*/values.sops.yaml")]):
        rel = path.relative_to(ROOT)
        values = yaml.safe_load(path.read_text()) or {}
        for entry in models(values):
            checks += 1
            if len(entry) != 3 or not SHA256.match(entry[0]):
                errors.append(f"{rel}: model line must be 'sha256 url filename': {' '.join(entry)}")
                continue
            sha, url, name = entry
            parsed = urlparse(url)
            match = HF_URL.match(parsed.path)
            if parsed.scheme != "https" or parsed.hostname != "huggingface.co" or not match:
                errors.append(f"{rel}: {name}: URL must be an https huggingface.co /resolve/<commit>/ link")
            elif not COMMIT.match(match["rev"]):
                errors.append(f"{rel}: {name}: URL is not pinned to a commit hash ({match['rev']})")
            elif match["file"] != name:
                errors.append(f"{rel}: {name}: file name differs from the URL ({match['file']})")
            elif online:
                actual = hf_sha256(match["repo"], match["rev"], match["file"])
                if actual != sha:
                    errors.append(f"{rel}: {name}: Hugging Face publishes {actual}, expected {sha}")

    for error in errors:
        print(f"FAIL {error}")
    print(f"{checks} model checks ({'online' if online else 'offline'}), {len(errors)} failed")
    return 1 if errors else 0


if __name__ == "__main__":
    sys.exit(main())
