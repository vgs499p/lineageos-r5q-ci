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

set +e
# OUT_DIR stays absolute for the other scripts; the build itself gets the default
# relative "out" (= $SRC/out), as Android 17 rejects some paths under an absolute OUT_DIR.
timeout -s INT -k 10m "${minutes}m" env OUT_DIR=out bash -c '
  source build/envsetup.sh >/dev/null
  lunch "$1" && m bacon -j"$(nproc)"
' _ "$LUNCH_TARGET"
rc=$?
set -e
kill "$monitor" 2>/dev/null || true

case $rc in
  0)       echo "result=done"    >> "$GITHUB_OUTPUT"; echo "Build finished" ;;
  124|137) echo "result=timeout" >> "$GITHUB_OUTPUT"; echo "Time budget used up; handing off to the next stage" ;;
  *)       echo "::error::Build failed (exit $rc). See out/error.log"; exit "$rc" ;;
esac
