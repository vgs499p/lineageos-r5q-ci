#!/usr/bin/env bash
# Host packages for a LineageOS build on ubuntu-24.04 (list follows the LineageOS wiki),
# plus btrfs-progs/zstd for the compressed build volume and the `repo` tool.
set -euo pipefail

sudo apt-get update -qq
sudo DEBIAN_FRONTEND=noninteractive apt-get install -y -qq --no-install-recommends \
  bc bison build-essential ccache curl flex g++-multilib gcc-multilib git git-lfs gnupg gperf \
  imagemagick protobuf-compiler python3-protobuf lib32readline-dev lib32z1-dev libdw-dev \
  libelf-dev lz4 libsdl1.2-dev libssl-dev libxml2 libxml2-utils lzop pngcrush rsync \
  schedtool squashfs-tools xsltproc zip zlib1g-dev python3 python-is-python3 \
  btrfs-progs zstd
sudo apt-get clean

git lfs install --skip-repo
git config --global user.name "LineageOS CI"
git config --global user.email "ci@localhost.invalid"
git config --global color.ui false

mkdir -p "$HOME/bin"
curl -fsSL https://storage.googleapis.com/git-repo-downloads/repo -o "$HOME/bin/repo"
chmod +x "$HOME/bin/repo"
echo "$HOME/bin" >> "$GITHUB_PATH"
