#!/usr/bin/env bash
# Prints the path of the official 1.3.0 kit, downloading it once if it is not here yet.
# This release is published only on chroma.pw, not on GitHub, and its licence does not allow passing the
# kit on, so the repository pins its checksum instead of the file.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
KIT="${SG_OFFICIAL_KIT:-$ROOT/vendor/releases/1.3.0/spoti.pw-1.3.0-kit.zip}"
if [ ! -f "$KIT" ]; then
  [ -z "${SG_OFFICIAL_KIT:-}" ] || { echo "no such kit: $KIT" >&2; exit 1; }
  echo "==> downloading the official 1.3.0 kit (17 MB)" >&2
  PART="$(mktemp "$KIT.XXXXXX")"
  trap 'rm -f "$PART"' EXIT
  curl -fsSL --retry 3 --connect-timeout 30 --max-time 900 \
    https://chroma.pw/api/patcher/v1.3.0 -o "$PART"
  python3 "$ROOT/scripts/prepare-official-kit.py" --verify "$PART"
  mv "$PART" "$KIT"
else
  python3 "$ROOT/scripts/prepare-official-kit.py" --verify "$KIT"
fi
printf '%s\n' "$KIT"
