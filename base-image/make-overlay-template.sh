#!/usr/bin/env bash
# DRAFT. Creates a tiny pre-formatted ext4 file used as the starting overlay disk.
# The app clones it and extends it to the size limit; the guest runs resize2fs at boot.
set -euo pipefail
OUT="${OUT:-out/overlay-template.img}"
mkdir -p "$(dirname "$OUT")"
truncate -s 256M "$OUT"
mkfs.ext4 -F -L skos-overlay "$OUT"
echo "Overlay template ready: $OUT"
