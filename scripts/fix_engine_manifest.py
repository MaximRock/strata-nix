#!/usr/bin/env python3
"""Patch an unpacked Strata engine manifest after NixOS ELF patching.

Strata verifies every file against engine-component.json and checks the
manifest's Ed25519 signature. Patching ELF binaries with patchelf changes
their bytes, so the recorded hashes must be updated. The original signature
cannot be valid after that; the manifest is marked unsigned. The Nix store
hash of the derivation still pins the exact files.

Usage: fix_engine_manifest.py ENGINE_DIR [--unsigned]
"""
from __future__ import annotations

import argparse
import hashlib
import json
from pathlib import Path


def sha256_file(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as stream:
        for block in iter(lambda: stream.read(1 << 20), b""):
            digest.update(block)
    return digest.hexdigest()


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("engine_dir", type=Path)
    parser.add_argument(
        "--unsigned",
        action="store_true",
        help="clear the signature (it cannot cover patched file hashes)",
    )
    args = parser.parse_args()

    folder = args.engine_dir
    manifest_path = folder / "engine-component.json"
    data = json.loads(manifest_path.read_text(encoding="utf-8-sig"))
    files = data.get("files")
    if not isinstance(files, list) or not files:
        raise SystemExit(f"{manifest_path}: no files list")

    changed = 0
    for item in files:
        rel = item["path"]
        target = folder / rel
        if not target.is_file():
            raise SystemExit(f"{manifest_path}: missing listed file {rel}")
        size = target.stat().st_size
        digest = sha256_file(target)
        if item.get("bytes") != size or item.get("sha256") != digest:
            changed += 1
        item["bytes"] = size
        item["sha256"] = digest

    if args.unsigned:
        data["signature"] = None
        data.pop("local", None)

    manifest_path.write_text(json.dumps(data, indent=2) + "\n", encoding="utf-8")
    print(f"updated manifest {manifest_path}: {len(files)} files, {changed} hashes changed")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
