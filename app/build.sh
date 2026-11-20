#!/usr/bin/env bash
set -euo pipefail

app_root="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
build_dir="$(mktemp -d -t retro-yt-app.XXXXXXXX)"
trap 'rm -rf -- "$build_dir"' EXIT
export THEOS="${THEOS:?Set THEOS to your Theos installation}"

mkdir -p "$app_root/artifacts"
rsync -a --exclude .theos --exclude packages --exclude artifacts "$app_root/" "$build_dir/"
cd "$build_dir"
make package FINALPACKAGE=1
cp packages/com.taisen.retroyt_*.deb "$app_root/artifacts/"
printf 'Package saved under %s/artifacts\n' "$app_root"
