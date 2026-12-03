#!/usr/bin/env bash
# Run `m bacon` for as long as this job's time budget allows, then stop it cleanly.
# Sends SIGINT (like Ctrl-C) so ninja finishes bookkeeping and deletes half-written
# outputs. The next stage resumes from the saved out/.
#
# Writes result=done|timeout to $GITHUB_OUTPUT. Exits non-zero on a real build error.
set -euo pipefail
: "${SRC:?}" "${LUNCH_TARGET:?}" "${JOB_START:?}" "${JOB_BUDGET_MIN:?}" "${PACK_RESERVE_MIN:?}"

cd "$SRC"
elapsed=$(( ($(date +%s) - JOB_START) / 60 ))
minutes=$(( JOB_BUDGET_MIN - elapsed - PACK_RESERVE_MIN ))
if (( minutes < 20 )); then
  echo "::error::Only ${minutes} min left to build after ${elapsed} min of setup"
  exit 1
fi
echo "Stage $STAGE: building for up to $minutes min (setup took $elapsed min)"

( while sleep 600; do
    echo "[monitor] $(df -h /build | tail -1) | $(free -g | awk '/Mem/{print "ram "$3"G"} /Swap/{print "swap "$3"G"}' | tr '\n' ' ')"
  done ) &
monitor=$!

# Peak RAM + swap in use, sampled every 15 s (the [monitor] lines are only every 10 min)
( peak=0; while sleep 15; do
    used=$(free -m | awk '/Mem/{m=$3} /Swap/{s=$3} END{print m+s}')
    (( used > peak )) && { peak=$used; echo "peak RAM+swap: ${peak} MiB at $(date -u +%H:%M:%S)" > /build/state/memory-peak.txt; }
  done ) &
peak_monitor=$!

deadline=$(( $(date +%s) + minutes * 60 ))

# Keep the runner agent alive under memory pressure: exempt it from the OOM killer
# and give the build the lowest CPU/IO priority, so it is the build that gets killed.
# run_m also caps the build's RAM (MemoryHigh) so the rest is pushed to swap and the
# system keeps a few GB of real memory for the runner's network heartbeat.
for pid in $(pgrep -f 'Runner.(Listener|Worker)|actions-runner|provjobd' || true); do
  echo -1000 | sudo tee "/proc/$pid/oom_score_adj" >/dev/null || true
done

# OUT_DIR stays absolute for the other scripts; the build itself gets the default
# relative "out" (= $SRC/out), as Android 17 rejects some paths under an absolute OUT_DIR.
run_m() {  # run_m TARGET: m TARGET until the deadline, SIGINT on timeout
  local left=$(( (deadline - $(date +%s)) / 60 ))
  (( left > 0 )) || return 124
  sudo -E systemd-run --quiet --scope --uid="$(id -u)" --gid="$(id -g)" \
    -p MemoryHigh="${BUILD_MEM_HIGH:-12G}" -p MemorySwapMax=infinity \
    env PATH="$PATH" HOME="$HOME" USER="$(id -un)" timeout -s INT -k 10m "${left}m" nice -n 19 ionice -c 3 env OUT_DIR=out bash -c '
    source build/envsetup.sh >/dev/null
    lunch "$1" && m "$2" -j"$(nproc)"
  ' _ "$LUNCH_TARGET" "$1"
}

# Phase 1: Soong/Kati analysis only. It needs more memory than RAM + zram + the disk
# swap file, so a temporary swap file on the build volume is added just for it, and
# removed again before compiling so out/ gets the space back. Later stages restore a
# large out/ and only re-check the analysis (a few minutes), so the file is sized to
# the free space, keeping some for the build, and skipped when too little is left.
ANALYSIS_SWAP_GB=${ANALYSIS_SWAP_GB:-40}
SWAP_KEEP_FREE_GB=${SWAP_KEEP_FREE_GB:-12}
free_gb=$(( $(df --output=avail -k /build | tail -1) / 1048576 ))
swap_gb=$(( free_gb - SWAP_KEEP_FREE_GB ))
(( swap_gb > ANALYSIS_SWAP_GB )) && swap_gb=$ANALYSIS_SWAP_GB
sudo rm -f /build/analysis.swap
use_swap=false
if (( swap_gb >= 4 )) \
   && sudo btrfs filesystem mkswapfile --size "${swap_gb}g" /build/analysis.swap \
   && sudo swapon --priority 1 /build/analysis.swap; then
  use_swap=true
  echo "Analysis swap: ${swap_gb}G (${free_gb}G free on /build)"
else
  sudo rm -f /build/analysis.swap
  echo "No analysis swap (${free_gb}G free on /build)"
fi
set +e
run_m nothing
rc=$?
set -e
if $use_swap; then sudo swapoff /build/analysis.swap; fi
sudo rm -f /build/analysis.swap

if [[ ${ANALYSIS_ONLY:-false} == true ]]; then
  kill "$monitor" "$peak_monitor" 2>/dev/null || true
  echo "::notice::Analysis exit code $rc; $(cat /build/state/memory-peak.txt 2>/dev/null || echo 'no peak recorded')"
  free -g; swapon --show
  if (( rc == 0 )); then echo "result=analysis" >> "$GITHUB_OUTPUT"; exit 0; fi
  echo "::error::Analysis failed (exit $rc). See out/error.log"; exit "$rc"
fi

# Compiling needs much less swap than analysis (~10 GB, mostly in zram), while
# packing the OTA needs extra disk. Shrink the disk swap file on / and add the
# freed space to /build as another device.
GROW_GB=${GROW_AFTER_ANALYSIS_GB:-18}
if (( rc == 0 && GROW_GB > 0 )) && [[ -f /swapfile ]]; then
  old_gb=$(( $(stat -c %s /swapfile) / 1073741824 ))
  if (( old_gb > GROW_GB )) && sudo swapoff /swapfile; then
    sudo rm -f /swapfile
    sudo fallocate -l "$(( old_gb - GROW_GB ))G" /swapfile && sudo chmod 600 /swapfile \
      && sudo mkswap -q /swapfile && sudo swapon --priority 10 /swapfile \
      || echo "::warning::could not recreate the smaller disk swap"
    size=$(( $(df --output=avail -k / | tail -1) / 1048576 - ${ROOT_RESERVE_GB:-6} ))
    if (( size >= 4 )) && sudo fallocate -l "${size}G" /build2.img; then
      sudo btrfs device add -f "$(sudo losetup --find --show /build2.img)" /build \
        && echo "Added ${size}G to /build; disk swap now $(( old_gb - GROW_GB ))G" \
        || echo "::warning::could not grow /build"
    fi
  fi
fi
df -h /build; free -g

# Phase 2: the real build, if analysis finished in time
if (( rc == 0 )); then
  set +e
  run_m bacon
  rc=$?
  set -e
fi
kill "$monitor" "$peak_monitor" 2>/dev/null || true

case $rc in
  0)       echo "result=done"    >> "$GITHUB_OUTPUT"; echo "Build finished" ;;
  124|137) echo "result=timeout" >> "$GITHUB_OUTPUT"; echo "Time budget used up; handing off to the next stage" ;;
  *)       echo "::error::Build failed (exit $rc). See out/error.log"; exit "$rc" ;;
esac
