#!/usr/bin/env bash
# Shallow-sync LineageOS + device trees into $SRC, as small as repo allows.
#
# Stage 1 records the exact revisions (pinned.xml). Later stages sync that pinned
# manifest, so every stage builds byte-identical source.
#
# Then every source file's mtime is set to one fixed old date. A fresh checkout
# normally gets "now" as mtime, which would make ninja think the restored out/
# is stale and rebuild everything. With constant source mtimes, the restored
# out/ (newer timestamps, preserved by tar) is seen as up to date.
set -euo pipefail
: "${SRC:?}" "${LINEAGE_BRANCH:?}"

STATE_DIR=/build/state
pinned=$STATE_DIR/pinned.xml
mkdir -p "$SRC" "$STATE_DIR"
cd "$SRC"

# -g ...: skip darwin (macOS) prebuilts, mips and other non-default projects.
repo init -u https://github.com/LineageOS/android.git -b "$LINEAGE_BRANCH" \
  --git-lfs --depth=1 --no-clone-bundle -g default,-darwin,-mips,-notdefault

args=(-c --no-tags --no-clone-bundle --optimized-fetch --force-sync -j"${SYNC_JOBS:-12}")
if [[ -f $pinned ]]; then
  # pinned.xml already contains the local-manifest projects; don't add them twice.
  rm -rf .repo/local_manifests
  args+=(-m "$pinned")
else
  mkdir -p .repo/local_manifests
  if compgen -G "$GITHUB_WORKSPACE/local_manifests/*.xml" >/dev/null; then
    # The manifests name lineage-24.0 branches; follow the branch being built.
    for f in "$GITHUB_WORKSPACE"/local_manifests/*.xml; do
      if [[ $(basename "$f") == gcc-prebuilts.xml ]] \
         && grep -rqs 'path="prebuilts/gcc/linux-x86/aarch64/aarch64-linux-android-4.9"' .repo/manifests/; then
        echo "GCC 4.9 prebuilts already in the LineageOS manifest"; continue
      fi
      sed "s/\"lineage-24\.0/\"$LINEAGE_BRANCH/g" "$f" > ".repo/local_manifests/$(basename "$f")"
    done
  else
    echo "::warning::No local_manifests/*.xml found; syncing LineageOS without device trees"
  fi
fi

repo sync "${args[@]}" || { echo "Sync failed, retrying gently"; repo sync "${args[@]}" -j4; }

if [[ ! -f $pinned ]]; then
  repo manifest -r -o "$pinned"
fi

bash "$GITHUB_WORKSPACE/scripts/extract-vendor.sh"

if [[ ${PRUNE_REPO:-1} == 1 ]]; then
  # The build doesn't need git history. Dropping the object store frees ~15-25 GB.
  # Side effect: `git` no longer works inside the tree (most build scripts don't care).
  rm -rf .repo/project-objects .repo/projects
fi

echo "Normalising source mtimes"
find "$SRC" -mindepth 1 \( -path "$SRC/.repo" -o -path "$SRC/out" \) -prune -o -print0 \
  | xargs -0 -n 4000 -P "$(nproc)" touch -h -c -d @946684800

df -h /build
