# LineageOS relay build on free GitHub Actions

Builds a full LineageOS ROM on **free, standard GitHub runners** (public repo). It gets
around the two limits that normally make this impossible:

| Limit | Workaround |
|---|---|
| Little free disk (about 14 GB by default) | Delete preinstalled SDKs. Join the free space on `/` and `/mnt` into one **btrfs volume with zstd compression** at `/build`. Shallow-sync without darwin prebuilts and git history. |
| 16 GB RAM | 20 GB swap file, low swappiness. |
| 6 h per job | **Relay:** build until the time budget runs out, stop ninja cleanly, stream `out/` as chunks under 2 GB into a temporary release, and trigger the next stage. That stage resumes exactly where ninja stopped. |
| 10 GB Actions cache | Not used. Release assets have no total size cap on public repos. |

## How resuming works

Ninja decides what to rebuild by comparing file mtimes. A fresh `repo sync` gives every
source file a new mtime, which would normally make ninja rebuild everything. So each
stage:

1. syncs the **pinned** manifest from stage 1, so the source is identical,
2. sets every source file's mtime to the same fixed date (2000-01-01),
3. restores `out/` with its original, newer mtimes (`tar --format=posix`).

Ninja then sees `out/` as up to date and continues. Each stage also uses the same
`BUILD_DATETIME`, `BUILD_NUMBER`, user name, host name and paths, so Soong doesn't
treat the build info as changed.

## Setup

1. Push this repo to GitHub as a **public** repo. Private repos only get limited free minutes.
2. Run **Actions → Probe runner capacity** to see the real disk, RAM and CPU after cleanup.
3. Copy `local_manifests/device.xml.example` to `local_manifests/device.xml` and fill in your device, common, kernel and vendor trees.
4. Run **Actions → LineageOS relay build**. Enter `device`, `lunch_target` (for example `lineage_<codename>-bp1a-userdebug`; the release part depends on the branch) and `lineage_branch`. Leave `stage` and `state_tag` alone.
5. Each stage queues the next one. The finished zip, images and `SHA256SUMS` appear as a prerelease.

If a stage fails with a real build error, the previous stage's state is kept. Fix the
trees and use **Re-run** on that failed run to continue from the same point.

## Expectations

- A cold build takes roughly 12-16 h of 4-core time, so expect about **3-5 stages, around a day of wall-clock time**. Each stage spends about 30-60 min re-syncing and restoring before it builds.
- Disk is the tightest limit. If the probe shows less than about 120 GB on `/build`, try `WITH_DEXPREOPT := false` in your device tree for test builds. It makes `out/` much smaller and the build faster.
- Kati may re-read the makefiles at the start of each stage (a few minutes). That's normal.

## Caveats

- **This hasn't been run on GitHub yet.** The shell logic was written for the ubuntu-24.04 runner, and disk sizes and preinstalled tools change between runner images.
- `PRUNE_REPO=1` (the default) deletes `.repo` objects after sync, so `git` doesn't work inside the tree. If some build step needs git, set `PRUNE_REPO: "0"` in the workflow env.
- The temporary state releases on a public repo contain everything in `out/`, including vendor blobs. They're deleted after each stage.
- Using releases as a build cache is a gray area of GitHub's intended use. Don't run many relays in parallel.
