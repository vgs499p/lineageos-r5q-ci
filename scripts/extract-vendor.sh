#!/usr/bin/env bash
# Fill vendor/samsung/ from the stock dump kept in a private repo's release.
# Nothing proprietary is stored in this public repo: the dump is downloaded with
# VENDOR_TOKEN (a read-only token for the private repo), extracted and deleted.
set -euo pipefail
: "${SRC:?}" "${DEVICE:?}" "${VENDOR_REPO:?}" "${FW_TAG:?}"

if [[ -z ${VENDOR_TOKEN:-} ]]; then
  echo "::error::VENDOR_TOKEN secret is not set; cannot fetch the proprietary files"
  exit 1
fi

dump=/build/stock
mkdir -p "$dump"
GH_TOKEN=$VENDOR_TOKEN gh release download "$FW_TAG" --repo "$VENDOR_REPO" -p 'stock-*.tar.zst.*' -D "$dump" --clobber
cat "$dump"/stock-*.tar.zst.* | zstd -d -T0 | tar -x -C "$dump"
rm -f "$dump"/stock-*.tar.zst.*

cd "$SRC/device/samsung/$DEVICE"
./extract-files.py "$dump/dump"
rm -rf "$dump"
