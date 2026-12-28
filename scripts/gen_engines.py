#!/usr/bin/env python3
"""Generate engines.json from the official Strata release feed.

Fetches the latest strata-feed.json (or reads --feed FILE), keeps the latest
Linux x86_64 engine package per (shape, backend, variant), resolves relative
asset URLs to the release download URL and writes pinned SRI hashes.

Usage:
  scripts/gen_engines.py [--feed URL|FILE] [--release-tag v0.2.38] [--out engines.json]
"""
from __future__ import annotations

import argparse
import base64
import hashlib
import json
import re
import urllib.request
from pathlib import Path

FEED_URL = "https://github.com/Niko1221/Strata/releases/latest/download/strata-feed.json"
PLATFORM = "linux-x86_64"

SHAPE_COMPONENT = {
    None: "strata-engine",
    "q4_lite": "strata-q4-lite",
    "glimmer": "strata-glimmer",
    "dsv41": "strata-dsv41",
    "hy4": "strata-hy4",
    "ling32": "strata-ling32",
    "nemochonk": "strata-nemochonk",
    "inkling2": "strata-inkling",
}


def version_key(value: str) -> tuple:
    return tuple(int(part) if part.isdigit() else 0 for part in re.split(r"[.\-+]", value))


def fetch(url: str) -> tuple[bytes, str]:
    with urllib.request.urlopen(url, timeout=30) as response:
        return response.read(), response.geturl()


def sri_sha256(hex_digest: str) -> str:
    raw = bytes.fromhex(hex_digest)
    return "sha256-" + base64.b64encode(raw).decode("ascii")


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--feed", default=FEED_URL)
    parser.add_argument("--release-tag", default="")
    parser.add_argument("--out", type=Path, default=Path("engines.json"))
    args = parser.parse_args()

    if args.feed.startswith(("http://", "https://")):
        payload, final_url = fetch(args.feed)
        m = re.search(r"/download/([^/]+)/[^/]+$", final_url)
        tag = args.release_tag or (m.group(1) if m else "")
    else:
        payload = Path(args.feed).read_bytes()
        tag = args.release_tag
    if not tag:
        raise SystemExit("release tag is unknown; pass --release-tag vX.Y.Z")
    feed_source = f"https://github.com/Niko1221/Strata/releases/download/{tag}/strata-feed.json"

    feed = json.loads(payload.decode("utf-8-sig"))
    base_release = f"https://github.com/Niko1221/Strata/releases/download/{tag}/"

    candidates = {}
    for section in ("engine", "shape_engines"):
        block = feed.get(section) or {}
        for pkg in block.get("packages") or []:
            if pkg.get("platform") != PLATFORM:
                continue
            shape = pkg.get("shape") or None
            backend = pkg.get("backend") or ""
            variant = pkg.get("variant") or ""
            key = (shape, backend, variant)
            old = candidates.get(key)
            if old is None or version_key(str(pkg.get("version", ""))) > version_key(str(old.get("version", ""))):
                candidates[key] = pkg

    engines = []
    names = set()
    for key in sorted(candidates, key=lambda k: ((k[0] or ""), k[1], k[2])):
        pkg = candidates[key]
        shape, backend, variant = key
        if shape not in SHAPE_COMPONENT:
            raise SystemExit(f"unknown shape {shape!r}")
        component_id = SHAPE_COMPONENT[shape]
        version = str(pkg["version"])
        folder_name = f"{version}-{PLATFORM}-{backend}" + (f"-{variant}" if variant else "")
        base_name = component_id
        attr_name = base_name + "-" + backend + (f"-{variant}" if variant else "")
        if attr_name in names:
            raise SystemExit(f"duplicate package attribute {attr_name}")
        names.add(attr_name)

        url = str(pkg["url"])
        if not url.startswith(("http://", "https://")):
            url = base_release + url
        sha256 = str(pkg["sha256"]).lower()
        if not re.fullmatch(r"[0-9a-f]{64}", sha256):
            raise SystemExit(f"{url}: bad sha256 {sha256!r}")

        rel = f"engine/{folder_name}" if shape is None else f"shapes/{shape}/engine/{folder_name}"
        engines.append(
            {
                "attr": attr_name,
                "componentId": component_id,
                "shape": shape,
                "version": version,
                "platform": PLATFORM,
                "backend": backend,
                "variant": variant,
                "archs": pkg.get("archs") or [],
                "folderName": folder_name,
                "componentRelPath": rel,
                "url": url,
                "sha256": sha256,
                "hash": sri_sha256(sha256),
                "size": int(pkg.get("size") or 0),
                "installedBytes": int(pkg.get("installed_bytes") or 0),
                "manifestSha256": pkg.get("manifest_sha256") or "",
                "buildId": pkg.get("build_id") or "",
                "minRuntime": pkg.get("min_runtime"),
                "minDriver": pkg.get("min_driver") or {},
                "features": pkg.get("features") or [],
                "notes": pkg.get("notes") or "",
            }
        )

    out = {
        "schema": 1,
        "feed": feed_source,
        "release": tag,
        "generatedAt": str(feed.get("generated_at") or ""),
        "engines": engines,
    }
    args.out.write_text(json.dumps(out, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
    print(f"wrote {args.out}: {len(engines)} engine packages (release {tag})")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
