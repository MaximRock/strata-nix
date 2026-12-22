#!/usr/bin/env bash
# Update strata.nix and engines.json from the latest official Strata release.
set -euo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
strata_nix="$repo_root/strata.nix"
engines_json="$repo_root/engines.json"
release_api="https://api.github.com/repos/Niko1221/Strata/releases/latest"
feed_url="https://github.com/Niko1221/Strata/releases/latest/download/strata-feed.json"

for cmd in curl jq python3 nix; do
  if ! command -v "$cmd" >/dev/null 2>&1; then
    echo "error: $cmd is required" >&2
    exit 1
  fi
done

tag="$(
  curl -fsSL "$release_api" |
    jq -r 'select(.draft == false and .prerelease == false) | .tag_name'
)"
if [[ -z "$tag" || "$tag" == "null" ]]; then
  echo "error: could not determine the latest Strata release" >&2
  exit 1
fi

work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
feed="$work/strata-feed.json"
curl -fsSL "$feed_url" -o "$feed"

read -r control_version control_hash < <(
  python3 - "$feed" <<'PY'
import base64
import json
import re
import sys

feed = json.load(open(sys.argv[1], encoding="utf-8-sig"))
for package in feed.get("control", {}).get("packages", []):
    if package.get("platform") != "linux-x86_64":
        continue
    url = str(package.get("url") or "")
    match = re.search(r"strata-control-([0-9][0-9.]*)-linux-x86_64\.tar\.gz$", url)
    if not match:
        continue
    digest = str(package.get("sha256") or "").lower()
    if not re.fullmatch(r"[0-9a-f]{64}", digest):
        raise SystemExit(f"invalid control sha256: {digest!r}")
    sri = "sha256-" + base64.b64encode(bytes.fromhex(digest)).decode("ascii")
    print(match.group(1), sri)
    break
else:
    raise SystemExit("linux-x86_64 Terminal package not found in feed")
PY
)
if [[ -z "${control_version:-}" || -z "${control_hash:-}" ]]; then
  echo "error: could not parse the Terminal package from the feed" >&2
  exit 1
fi

python3 - "$strata_nix" "$tag" "$control_version" "$control_hash" <<'PY'
import pathlib
import re
import sys

path = pathlib.Path(sys.argv[1])
tag, version, digest = sys.argv[2:5]
text = path.read_text(encoding="utf-8")

replacements = [
    (r'^(\s*releaseTag = ")[^"]*(";\s*)$', rf"\g<1>{tag}\g<2>"),
    (r'^(\s*version = ")[^"]*(";\s*)$', rf"\g<1>{version}\g<2>"),
    (r'^(\s*hash = ")[^"]*(";\s*)$', rf"\g<1>{digest}\g<2>"),
]
for pattern, replacement in replacements:
    text, count = re.subn(pattern, replacement, text, count=1, flags=re.M)
    if count != 1:
        raise SystemExit(f"could not update {path} with pattern {pattern!r}")
path.write_text(text, encoding="utf-8")
PY

python3 "$repo_root/scripts/gen_engines.py" \
  --feed "$feed" \
  --release-tag "$tag" \
  --out "$engines_json"

if git -C "$repo_root" diff --quiet -- strata.nix engines.json; then
  echo "Strata is already up to date: $tag (Terminal $control_version)"
  exit 0
fi

echo "Updating Strata to $tag (Terminal $control_version)"
if ! (cd "$repo_root" && nix build .#strata --no-link); then
  echo "error: nix build .#strata failed; strata.nix and engines.json were left updated for inspection" >&2
  exit 1
fi
echo "Strata $tag updated successfully"
