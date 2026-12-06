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

repo sync "${args[@]}" || {
  echo "Sync failed, retrying gently"
  df -h /build; sudo btrfs filesystem usage /build | head -12 || true
  du -sh .repo/project-objects .repo/projects 2>/dev/null | cat
  du -s .repo/project-objects/* 2>/dev/null | sort -n | tail -5
  find .repo -name 'tmp_pack_*' -delete 2>/dev/null || true
  repo sync "${args[@]}" -j4
}

changed=$STATE_DIR/changed-files
: > "$changed"
if [[ ! -f $pinned ]]; then
  repo manifest -r -o "$pinned"
else
  # Our own trees (remote "me") follow their branch tips, so fixes reach a running
  # relay. Files that differ from the previous stage are listed, to be given a new
  # mtime below; ninja would miss them otherwise. pinned.xml is updated in place
  # and saved with the next state.
  while read -r path upstream; do
    git -C "$path" fetch -q --depth=1 me "$upstream"
    new=$(git -C "$path" rev-parse FETCH_HEAD)
    [[ $new == "$(git -C "$path" rev-parse HEAD)" ]] && continue
    echo "$path: following $upstream to $new"
    git -C "$path" diff --name-only HEAD FETCH_HEAD | sed "s|^|$SRC/$path/|" >> "$changed"
    git -C "$path" checkout -q --detach FETCH_HEAD
    sed -i "/path=\"$(sed 's/[\/&]/\\&/g' <<< "$path")\"/s/revision=\"[0-9a-f]*\"/revision=\"$new\"/" "$pinned"
  done < <(python3 -I - "$pinned" <<'PY'
import sys, xml.etree.ElementTree as ET
for p in ET.parse(sys.argv[1]).getroot().iter('project'):
    if p.get('remote') == 'me' and p.get('upstream'):
        print(p.get('path'), p.get('upstream'))
PY
)
fi

# Device trees kept in this repo (device-trees/; trees/ is gitignored) are copied over the synced source.
if [[ -d $GITHUB_WORKSPACE/device-trees ]]; then
  cp -a "$GITHUB_WORKSPACE/device-trees/." "$SRC/"
  find "$GITHUB_WORKSPACE/device-trees" -type f | sed "s|^$GITHUB_WORKSPACE/device-trees/|$SRC/|" >> "$changed"
fi

if [[ -n ${VENDOR_REPO:-} ]]; then
  bash "$GITHUB_WORKSPACE/scripts/extract-vendor.sh"
fi

# vendor/samsung is regenerated from the device trees every stage. When those
# changed (proprietary-files.txt, blob fixups), its Android.bp and fixed-up blobs
# may differ too, so mark all of it as new; re-copying blobs is cheap.
if [[ -d $SRC/vendor/samsung ]] && grep -q "^$SRC/device/samsung/" "$changed"; then
  find "$SRC/vendor/samsung" -type f >> "$changed"
fi

if [[ ${PRUNE_REPO:-1} == 1 ]]; then
  # The build doesn't need git history. Dropping the object store frees ~15-25 GB.
  # Side effect: `git` no longer works inside the tree (most build scripts don't care).
  rm -rf .repo/project-objects .repo/projects
  # Lineage's build-manifest.xml rule runs `repo manifest -r`, which needs the
  # projects removed above. Answer it with the same manifest, saved in pinned.xml.
  printf '#!/usr/bin/env python3\nimport sys\nsys.stdout.write(open("%s").read())\n' \
    "$pinned" > .repo/repo/repo
fi

echo "Normalising source mtimes"
find "$SRC" -mindepth 1 \( -path "$SRC/.repo" -o -path "$SRC/out" \) -prune -o -print0 \
  | xargs -0 -n 4000 -P "$(nproc)" touch -h -c -d @946684800
if [[ -s $changed ]]; then
  echo "Marking $(wc -l < "$changed") changed files as new"
  xargs -d '\n' touch -h -c < "$changed"
fi

df -h /build
