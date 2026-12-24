#!/usr/bin/env bash
# Prints the path of the official 1.2.0 kit, downloading it once if it is not here yet.
# The kit is over GitHub's 100 MB file limit, so the repository pins its checksum instead of the file.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
KIT="${SG_OFFICIAL_KIT:-$ROOT/vendor/releases/1.2.0/spoti.pw-1.2.0-kit.zip}"
if [ ! -f "$KIT" ]; then
  [ -z "${SG_OFFICIAL_KIT:-}" ] || { echo "no such kit: $KIT" >&2; exit 1; }
  echo "==> downloading the official 1.2.0 kit (118 MB)" >&2
  PART="$(mktemp "$KIT.XXXXXX")"
  trap 'rm -f "$PART"' EXIT
  curl -fsSL --retry 3 --connect-timeout 30 --max-time 900 \
    https://github.com/skopevoj/spoti.pw/releases/download/v1.2.0/spoti.pw-1.2.0-kit.zip -o "$PART"
  python3 "$ROOT/scripts/prepare-official-kit.py" --verify "$PART"
  mv "$PART" "$KIT"
else
  python3 "$ROOT/scripts/prepare-official-kit.py" --verify "$KIT"
fi
printf '%s\n' "$KIT"
