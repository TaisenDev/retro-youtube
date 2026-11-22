#!/usr/bin/env bash
set -euo pipefail

app_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../app" && pwd)"
vendor="$app_root/Vendor/GoogleCast"
archive="$vendor/GoogleCastSDK-ios-4.2.0.zip"
sdk="$vendor/GoogleCastSDK-ios-4.2.0/GoogleCast.framework"
lipo="${THEOS:?Set THEOS to your Theos installation}/toolchain/linux/iphone/bin/lipo"
url="https://developers.google.com/cast/downloads/GoogleCastSDK-ios-4.2.0.zip"
expected_sha256="f97dee741c3dac7ec939bf2b51972fa8f7f373330b105e81c7fba4385dd7343f"

mkdir -p "$vendor"
if [[ ! -f "$archive" ]]; then
    command -v curl >/dev/null || { echo "Instala curl para descargar el SDK oficial." >&2; exit 1; }
    curl --fail --location --retry 2 --output "$archive.part" "$url"
    mv "$archive.part" "$archive"
fi

actual_sha256="$(sha256sum "$archive" | cut -d ' ' -f 1)"
if [[ "$actual_sha256" != "$expected_sha256" ]]; then
    rm -f -- "$archive"
    echo "La suma del SDK de Google Cast no coincide; se eliminó el archivo descargado." >&2
    exit 1
fi

command -v unzip >/dev/null || { echo "Instala unzip para preparar el SDK." >&2; exit 1; }
unzip -q -o "$archive" -d "$vendor"
[[ -f "$sdk/GoogleCast" && -d "$sdk/Headers" ]] || {
    echo "El paquete descargado no contiene el framework esperado." >&2
    exit 1
}
[[ -x "$lipo" ]] || { echo "No se encontró el lipo de Theos en $lipo." >&2; exit 1; }
architectures="$("$lipo" -archs "$sdk/GoogleCast")"
if [[ "$architectures" != armv7 ]]; then
    "$lipo" -thin armv7 "$sdk/GoogleCast" -output "$sdk/GoogleCast.armv7"
    mv "$sdk/GoogleCast.armv7" "$sdk/GoogleCast"
fi
printf 'Google Cast SDK 4.2.0 verificado y reducido a armv7 (SHA-256 %s).\n' "$actual_sha256"
