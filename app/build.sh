#!/usr/bin/env bash
set -euo pipefail

app_root="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
build_dir="$(mktemp -d -t retro-yt-app.XXXXXXXX)"
trap 'rm -rf -- "$build_dir"' EXIT
export THEOS="${THEOS:?Set THEOS to your Theos installation}"

bash "$(dirname "$app_root")/tools/fetch-google-cast-sdk.sh"
cast_sdk_root="$app_root/Vendor/GoogleCast/GoogleCastSDK-ios-4.2.0"
cast_sdk="$cast_sdk_root/GoogleCast.framework"

mkdir -p "$app_root/artifacts"
rsync -a --exclude .theos --exclude packages --exclude artifacts --exclude Vendor "$app_root/" "$build_dir/"
mkdir -p "$build_dir/Vendor/GoogleCast" "$build_dir/Resources"
ln -s "$cast_sdk_root" "$build_dir/Vendor/GoogleCast/GoogleCastSDK-ios-4.2.0"
cp -R "$cast_sdk/GoogleCastCoreResources.bundle" "$build_dir/Resources/"
cd "$build_dir"
make package FINALPACKAGE=1
cp packages/com.taisen.retroyt_*.deb "$app_root/artifacts/"
printf 'Package saved under %s/artifacts\n' "$app_root"
