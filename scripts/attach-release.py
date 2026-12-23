"""Attach verified release assets without replacing existing downloads."""
import argparse
import hashlib
import json
from pathlib import Path
import subprocess


def pending_uploads(directory, tag, release):
    if release["isDraft"]:
        raise ValueError("Release must be published")
    directory = Path(directory)
    expected = [f"nb-vehicle-exchange-{tag}-cfx-portal.zip", "CONTENTS.json", "SHA256SUMS.txt"]
    checksums = {}
    for line in (directory / "SHA256SUMS.txt").read_text(encoding="ascii").splitlines():
        digest, name = line.split("  ", 1)
        checksums[name] = digest
    if set(checksums) != set(expected[:2]):
        raise ValueError("Unexpected checksum inventory")
    existing = {asset["name"]: asset for asset in release["assets"]}
    pending = []
    for name in expected:
        path = directory / name
        digest = hashlib.sha256(path.read_bytes()).hexdigest()
        if name in checksums and checksums[name] != digest:
            raise ValueError(f"Checksum mismatch: {name}")
        if name in existing:
            if existing[name].get("digest") != "sha256:" + digest or existing[name].get("state") != "uploaded":
                raise ValueError(f"Existing release asset differs; refusing replacement: {name}")
        else:
            pending.append(path)
    return pending


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--directory", type=Path, required=True)
    parser.add_argument("--tag", required=True)
    args = parser.parse_args()
    def inspect():
        return json.loads(subprocess.check_output(
            ["gh", "release", "view", args.tag, "--json", "isDraft,assets"], text=True))
    pending = pending_uploads(args.directory, args.tag, inspect())
    for path in pending:
        subprocess.run(["gh", "release", "upload", args.tag, str(path)], check=True)
    if pending_uploads(args.directory, args.tag, inspect()):
        raise ValueError("Release attachment verification failed")
    print("Verified all three release attachments")


if __name__ == "__main__":
    main()
