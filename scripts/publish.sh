#!/usr/bin/env bash
# Publish the finished flashable zip and key images as a GitHub prerelease.
set -euo pipefail
: "${OUT_DIR:?}" "${DEVICE:?}"

zip=$(find "$OUT_DIR/target/product" -maxdepth 2 -name 'lineage-*.zip' -printf '%T@ %p\n' \
      | sort -n | tail -1 | cut -d' ' -f2-)
[[ -n $zip ]] || { echo "::error::No lineage-*.zip found"; exit 1; }
cd "$(dirname "$zip")"

files=("$(basename "$zip")")
for img in boot.img vendor_boot.img recovery.img dtbo.img vbmeta.img; do
  if [[ -f $img ]]; then files+=("$img"); fi
done
sha256sum "${files[@]}" > SHA256SUMS
files+=(SHA256SUMS)

tag="lineage-${DEVICE}-$(date -u +%Y%m%d-%H%M)"
gh release create "$tag" "${files[@]}" -R "$GITHUB_REPOSITORY" --prerelease --target "$GITHUB_SHA" \
  --title "LineageOS for $DEVICE (unofficial test build)" \
  --notes "Built by CI from \`$LINEAGE_BRANCH\`, \`$LUNCH_TARGET\`. Unofficial and untested. Flash at your own risk."
echo "Published $tag" | tee -a "$GITHUB_STEP_SUMMARY"
