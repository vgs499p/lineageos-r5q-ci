#!/usr/bin/env bash
# Turn a stock GitHub runner into one large, compressed build volume at /build:
#   1. delete preinstalled SDKs the AOSP build never touches (tens of GB)
#   2. add swap (16 GB RAM alone is not enough for metalava/R8/linking at -j4)
#   3. join the free space on / and /mnt into ONE btrfs volume with zstd compression,
#      so source + out/ get roughly 1.5-2x more room than the raw disk size.
set -euo pipefail

MNT=/build
SWAP_GB=${SWAP_GB:-28}
ROOT_RESERVE_GB=${ROOT_RESERVE_GB:-6}   # left on / for the runner, logs, /tmp

report() { echo "::group::$1"; df -h / /mnt 2>/dev/null || true; free -h; nproc; echo "::endgroup::"; }
avail_gb() { echo $(( $(df --output=avail -k "$1" | tail -1) / 1048576 )); }

report "Disk before cleanup"

sudo swapoff -a || true
sudo rm -f /swapfile /mnt/swapfile
sudo rm -rf \
  /usr/share/dotnet /usr/local/lib/android /opt/ghc /usr/local/.ghcup /opt/hostedtoolcache \
  /usr/share/swift /usr/local/share/powershell /usr/local/share/chromium /usr/local/lib/node_modules \
  /opt/microsoft /opt/google /opt/az /usr/share/miniconda /usr/lib/jvm /usr/local/julia* \
  /usr/local/share/vcpkg /opt/pipx /usr/share/az_* || true
if command -v docker >/dev/null; then sudo docker system prune -af >/dev/null 2>&1 || true; fi
sudo apt-get clean

report "Disk after cleanup"

separate_mnt=false
if mountpoint -q /mnt && [[ $(stat -c %d /) != "$(stat -c %d /mnt)" ]]; then
  separate_mnt=true
fi

# Swap goes on /mnt when it is its own disk, so it does not compete with / for IO.
swapdir=/
if $separate_mnt; then swapdir=/mnt; fi
sudo fallocate -l "${SWAP_GB}G" "${swapdir%/}/swapfile"
sudo chmod 600 "${swapdir%/}/swapfile"
sudo mkswap -q "${swapdir%/}/swapfile"
sudo swapon --priority 10 "${swapdir%/}/swapfile"

# Soong's analysis of Android 17 needs more than RAM + 20 GB swap. Its Go heap
# compresses well, so zram (compressed swap in RAM) is used before the disk swap.
ZRAM_GB=${ZRAM_GB:-16}
if sudo modprobe zram num_devices=1 2>/dev/null; then
  # Newer runner images already set up zram0 as swap; reset it before resizing
  sudo swapoff /dev/zram0 2>/dev/null || true
  echo 1 | sudo tee /sys/block/zram0/reset >/dev/null
  echo zstd | sudo tee /sys/block/zram0/comp_algorithm >/dev/null || true
  echo "${ZRAM_GB}G" | sudo tee /sys/block/zram0/disksize >/dev/null
  sudo mkswap -q /dev/zram0
  sudo swapon --priority 100 /dev/zram0
else
  echo "::warning::zram not available; disk swap only"
fi
sudo sysctl -q vm.swappiness=100

devs=()
add_loop() {
  local dir=$1 reserve=$2 size
  size=$(( $(avail_gb "$dir") - reserve ))
  if (( size < 10 )); then echo "Skipping $dir (only ${size}G usable)"; return 0; fi
  sudo fallocate -l "${size}G" "${dir%/}/build.img"
  devs+=("$(sudo losetup --find --show "${dir%/}/build.img")")
  echo "Using ${size}G from $dir"
}
add_loop / "$ROOT_RESERVE_GB"
if $separate_mnt; then add_loop /mnt 1; fi
(( ${#devs[@]} )) || { echo "::error::No usable disk space found"; exit 1; }

# -d single: no RAID, just concatenate the devices. -m single: don't waste space on dup metadata.
sudo mkfs.btrfs -q -f -L build -d single -m single "${devs[@]}"
sudo btrfs device scan >/dev/null
sudo mkdir -p "$MNT"
sudo mount -o compress-force=zstd:1,noatime,space_cache=v2 "${devs[0]}" "$MNT"
sudo chown "$(id -u):$(id -g)" "$MNT"

size_gb=$(( $(df --output=size -k "$MNT" | tail -1) / 1048576 ))
echo "BUILD_VOLUME_GB=$size_gb" >> "$GITHUB_ENV"
report "Final layout"
echo "/build: ${size_gb}G raw, zstd-compressed"
if (( size_gb < 100 )); then
  echo "::warning::/build is only ${size_gb}G raw; a full LineageOS build may not fit"
fi
