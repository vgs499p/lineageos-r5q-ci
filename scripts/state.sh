#!/usr/bin/env bash
# Pass build state between relay stages through a temporary GitHub prerelease.
#
# Why releases: release assets have no total size cap on public repos (only 2 GiB
# per file), and unlike the 10 GB Actions cache they hold a whole out/ directory.
# out/ is streamed through tar | zstd | split, and each chunk is uploaded and
# deleted as soon as it's written, so packing needs almost no free disk.
# Restoring streams the same way in reverse.
#
#   state.sh meta      stage 1: freeze build env; later stages: fetch pinned.xml + env
#   state.sh restore   download + unpack out/ from $STATE_TAG
#   state.sh save      pack + upload out/ to a new tag (sets NEW_STATE_TAG)
#   state.sh next      trigger the next stage of this workflow
set -euo pipefail

STATE_DIR=/build/state
CHUNK=${CHUNK:-1900M}
mkdir -p "$STATE_DIR"

case ${1:?usage: state.sh meta|restore|save|next} in
meta)
  if [[ -z ${STATE_TAG:-} ]]; then
    # Frozen for every stage. If these changed between stages, Soong/Kati would
    # treat build info as changed and rebuild more than necessary.
    {
      echo "BUILD_DATETIME=$(date +%s)"
      echo "BUILD_NUMBER=eng.$(date -u +%Y%m%d.%H%M%S)"
    } > "$STATE_DIR/state.env"
  else
    gh release download "$STATE_TAG" -p pinned.xml -p state.env -D "$STATE_DIR" --clobber
  fi
  cat "$STATE_DIR/state.env" >> "$GITHUB_ENV"
  cat "$STATE_DIR/state.env"
  ;;

restore)
  : "${STATE_TAG:?}"
  mapfile -t parts < <(gh release view "$STATE_TAG" --json assets -q '.assets[].name' \
                        | grep '^out\.tar\.zst\.' | sort)
  (( ${#parts[@]} )) || { echo "::error::No out/ chunks in release $STATE_TAG"; exit 1; }
  echo "Restoring out/ from ${#parts[@]} chunks"
  for p in "${parts[@]}"; do
    gh release download "$STATE_TAG" -p "$p" -O -
  done | zstd -d -T0 | tar -x -C "$(dirname "${OUT_DIR:?}")"
  du -sh "${OUT_DIR:?}" || true
  ;;

save)
  : "${OUT_DIR:?}" "${DEVICE:?}" "${STAGE:?}"
  tag="state-${DEVICE}-${GITHUB_RUN_ID}"
  gh release create "$tag" --prerelease --target "$GITHUB_SHA" \
    --title "Temporary build state: $DEVICE stage $STAGE" \
    --notes "Intermediate CI build state. The next stage deletes it automatically."
  gh release upload "$tag" "$STATE_DIR/pinned.xml" "$STATE_DIR/state.env"

  export tag STATE_DIR
  # --format=posix keeps nanosecond mtimes, which ninja's up-to-date checks rely on.
  tar --format=posix -C "$(dirname "$OUT_DIR")" -cf - "$(basename "$OUT_DIR")" \
    | zstd -T0 -3 \
    | split -b "$CHUNK" -d -a 3 --filter='"$GITHUB_WORKSPACE/scripts/state.sh" _chunk "$FILE"' - out.tar.zst.
  echo "NEW_STATE_TAG=$tag" >> "$GITHUB_ENV"
  ;;

_chunk)  # called by split --filter: chunk data on stdin, name in $2
  f="$STATE_DIR/$2"
  cat > "$f"
  for try in 1 2 3; do
    if gh release upload "$tag" "$f" --clobber; then break; fi
    (( try == 3 )) && { echo "::error::Upload of $2 failed"; exit 1; }
    sleep $(( try * 20 ))
  done
  echo "uploaded $2 ($(du -h "$f" | cut -f1))"
  rm -f "$f"
  ;;

next)
  # $GITHUB_ENV only reaches later steps; save and next usually share one step.
  NEW_STATE_TAG=${NEW_STATE_TAG:-state-${DEVICE:?}-${GITHUB_RUN_ID:?}}
  gh workflow run build.yml --ref "$GITHUB_REF_NAME" \
    -f device="$DEVICE" -f lunch_target="$LUNCH_TARGET" -f lineage_branch="$LINEAGE_BRANCH" \
    -f max_stages="$MAX_STAGES" -f stage="$(( STAGE + 1 ))" -f state_tag="$NEW_STATE_TAG"
  echo "Queued stage $(( STAGE + 1 ))"
  ;;

*) echo "unknown command $1"; exit 2 ;;
esac
