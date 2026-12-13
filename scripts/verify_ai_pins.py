"""Verify that everything the AI namespace downloads is pinned and matches its source.

Offline (default, used on every pull request):
  - every container image is pinned by digest (except the files listed in TAG_ONLY) and never uses the `latest` tag
  - every model in a models.txt has a 64-hex SHA256 and an https URL pinned to a commit hash

Online (--online, needs network and docker buildx):
  - each image digest still matches what the registry serves for its tag
  - each model SHA256 matches the hash Hugging Face publishes for that commit
Nothing is changed: a mismatch is printed and the exit code is 1.
"""

import argparse
from pathlib import Path
import json
import re
import subprocess
import sys
from urllib.parse import urlparse
from urllib.request import urlopen

import yaml

ROOT = Path(__file__).resolve().parents[1]
APPS = ROOT / "kubernetes/apps/ai"
# Images deliberately left on a tag only (owner's decision). Everything else must be digest-pinned.
TAG_ONLY = {"kubernetes/apps/ai/agentgateway/values.sops.yaml"}
DIGEST = re.compile(r"^sha256:[0-9a-f]{64}$")
SHA256 = re.compile(r"^[0-9a-f]{64}$")
COMMIT = re.compile(r"^[0-9a-f]{40}$")
HF_URL = re.compile(r"^/(?P<repo>[^/]+/[^/]+)/resolve/(?P<rev>[^/]+)/(?P<file>.+)$")


def load(path):
    return yaml.safe_load(path.read_text()) or {}


def images(values):
    """Yield (where, repository, tag, digest) for the main image and init containers."""
    image = values.get("image") or {}
    if image.get("repository"):
        yield "image", image["repository"], image.get("tag"), image.get("digest")
    for container in values.get("initContainers") or []:
        ref = container.get("image", "")
        repo, _, digest = ref.partition("@")
        name, _, tag = repo.rpartition(":") if ":" in repo.rsplit("/", 1)[-1] else (repo, "", None)
        yield f"initContainer {container.get('name')}", name, tag, digest or None


def models(values):
    text = ((values.get("configmap") or {}).get("data") or {}).get("models.txt", "")
    for line in text.splitlines():
        line = line.strip()
        if line and not line.startswith("#"):
            yield line.split()


def digest_of(repository, tag):
    out = subprocess.run(
        ["docker", "buildx", "imagetools", "inspect", f"{repository}:{tag}"],
        capture_output=True, text=True, check=False,
    )
    for line in out.stdout.splitlines():
        if line.startswith("Digest:"):
            return line.split()[1]
    return None


def hf_sha256(repo, rev, file):
    with urlopen(f"https://huggingface.co/api/models/{repo}/revision/{rev}?blobs=true", timeout=60) as r:
        info = json.load(r)
    for sibling in info.get("siblings", []):
        if sibling["rfilename"] == file:
            return (sibling.get("lfs") or {}).get("sha256")
    return None


def main():
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--online", action="store_true", help="also compare against the registry and Hugging Face")
    online = parser.parse_args().online

    errors, checks = [], 0
    for path in sorted([*APPS.glob("*/values.yaml"), *APPS.glob("*/values.sops.yaml")]):
        rel = path.relative_to(ROOT)
        values = load(path)
        for where, repository, tag, digest in images(values):
            if str(rel) in TAG_ONLY:
                continue
            checks += 1
            if not digest or not DIGEST.match(digest):
                errors.append(f"{rel}: {where} {repository} is not pinned by digest")
            elif tag == "latest":
                errors.append(f"{rel}: {where} {repository} uses the latest tag")
            elif online:
                actual = digest_of(repository, tag) if tag else None
                if actual != digest:
                    errors.append(f"{rel}: {where} {repository}:{tag} is {actual}, expected {digest}")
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
    print(f"{checks} pin checks ({'online' if online else 'offline'}), {len(errors)} failed")
    return 1 if errors else 0


if __name__ == "__main__":
    sys.exit(main())
