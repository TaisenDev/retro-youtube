#!/usr/bin/env bash
set -euo pipefail

package_id=com.taisen.retroyt
application=RetroYT
app_directory=app
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

fail() {
    printf '%s\n' "$*" >&2
    exit 1
}

repo_git() {
    git -c safe.directory="$root" -C "$root" "$@"
}

usage() {
    printf 'Uso: %s prepare | verify <carpeta> | tag <carpeta> [--sign]\n' "$0" >&2
    exit 2
}

if (( $# == 0 )); then usage; fi
mode=$1
case "$mode" in
    prepare) [[ $# == 1 ]] || usage ;;
    verify) [[ $# == 2 ]] || usage ;;
    tag) [[ $# == 2 || ( $# == 3 && "$3" == --sign ) ]] || usage ;;
    *) usage ;;
esac

export THEOS="${THEOS:?Indica la ruta de Theos en THEOS}"
THEOS="$(cd "$THEOS" && pwd)"
toolchain="$THEOS/toolchain/linux/iphone/bin"
for executable in otool lipo ldid; do
    [[ -x "$toolchain/$executable" ]] || fail "Falta $executable en $toolchain."
done

scratch=$(mktemp -d "${TMPDIR:-/tmp}/ipad-release.XXXXXXXX")
staging=
cleanup() {
    rm -rf -- "$scratch"
    if [[ -n "$staging" ]]; then rm -rf -- "$staging"; fi
}
trap cleanup EXIT

valid_version() {
    [[ "$1" =~ ^(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)$ ]]
}

plist_xml() {
    if LC_ALL=C head -c 8 "$1" | LC_ALL=C grep -q '^bplist00'; then
        if command -v plistutil >/dev/null; then
            plistutil -i "$1" -o - -f xml
        elif command -v plutil >/dev/null; then
            plutil -convert xml1 -o - "$1"
        else
            fail "Instala plistutil o plutil para leer plists binarios."
        fi
    else
        cat "$1"
    fi
}

plist_string() {
    tr -d '\r\n' | sed -nE "s@.*<key>$1</key>[[:space:]]*<string>([^<]*)</string>.*@\1@p"
}

verify_package() {
    local package=$1 version=$2 app binary info
    [[ "$(dpkg-deb -f "$package" Package)" == "$package_id" ]] || fail "Identificador Debian incorrecto."
    [[ "$(dpkg-deb -f "$package" Version)" == "$version" ]] || fail "Versión Debian incorrecta."
    [[ "$(dpkg-deb -f "$package" Architecture)" == iphoneos-arm ]] || fail "Arquitectura Debian incorrecta."
    [[ "$(dpkg-deb -f "$package" Depends)" == 'firmware (>= 8.0)' ]] || fail "Dependencia de iOS incorrecta."

    dpkg-deb -x "$package" "$scratch/extracted"
    app="$scratch/extracted/Applications/$application.app"
    binary="$app/$application"
    [[ "$("$toolchain/lipo" -archs "$binary")" == armv7 ]] || fail "El ejecutable debe ser armv7."
    "$toolchain/otool" -l "$binary" > "$scratch/load-commands"
    grep -A3 'LC_VERSION_MIN_IPHONEOS' "$scratch/load-commands" |
        grep -Eq '^[[:space:]]+version 8\.0$' || fail "El binario no tiene destino iOS 8.0."
    grep -q 'LC_CODE_SIGNATURE' "$scratch/load-commands" || fail "El binario carece de firma de paquete."
    "$toolchain/ldid" -e "$binary" > "$scratch/entitlements.plist"

    info=$(plist_xml "$app/Info.plist")
    [[ "$(plist_string CFBundleIdentifier <<< "$info")" == "$package_id" ]] || fail "Bundle ID incorrecto."
    [[ "$(plist_string CFBundleShortVersionString <<< "$info")" == "$version" ]] || fail "La versión del bundle debe coincidir con control."
    [[ "$(plist_string MinimumOSVersion <<< "$info")" == 8.0 ]] || fail "Versión mínima incorrecta en Info.plist."
    local flat_info
    flat_info=$(tr -d '\r\n' <<< "$info")
    [[ "$flat_info" =~ \<key\>UIDeviceFamily\</key\>[[:space:]]*\<array\>[^\<]*\<integer\>(1\</integer\>[[:space:]]*\<integer\>)?2\</integer\> ]] ||
        fail "El paquete debe declarar iPad en UIDeviceFamily."

}

verify_release() {
    local release_dir=$1 version artifact checksum expected
    version=$(sed -n 's/^Tag: v//p' "$release_dir/RELEASE.txt")
    valid_version "$version" || fail "Versión inválida en RELEASE.txt."
    [[ "$(sed -n 's/^Package: //p' "$release_dir/RELEASE.txt")" == "$package_id" ]] || fail "Identificador incorrecto en RELEASE.txt."
    artifact="${package_id}_${version}_iphoneos-arm.deb"
    checksum=$(sha256sum "$release_dir/$artifact")
    expected="${checksum%% *}  $artifact"
    [[ "$(cat "$release_dir/SHA256SUMS")" == "$expected" ]] || fail "SHA-256 del paquete incorrecto."
    [[ "$(sed -n 's/^SHA256: //p' "$release_dir/RELEASE.txt")" == "${checksum%% *}" ]] ||
        fail "SHA-256 no coincide con RELEASE.txt."
    verify_package "$release_dir/$artifact" "$version"
    printf 'Verificado: %s · armv7 · iOS 8.0\n' "$artifact"
}

if [[ "$mode" != prepare ]]; then
    release_dir="$(cd "$2" && pwd)"
    verify_release "$release_dir"
    if [[ "$mode" == tag ]]; then
        tag=$(sed -n 's/^Tag: //p' "$release_dir/RELEASE.txt")
        commit=$(sed -n 's/^Commit: //p' "$release_dir/RELEASE.txt")
        [[ "$commit" =~ ^([[:xdigit:]]{40}|[[:xdigit:]]{64})$ ]] || fail "Commit inválido en RELEASE.txt."
        [[ "$(repo_git rev-parse --verify "$commit^{commit}")" == "$commit" ]] || fail "El commit no existe en este repositorio."
        version=$(repo_git show "$commit:$app_directory/control" | sed -n 's/^Version: //p')
        [[ "$tag" == "v$version" ]] || fail "La versión no coincide con el commit."
        tag_flag=-a
        if [[ "${3:-}" == --sign ]]; then tag_flag=-s; fi
        repo_git tag "$tag_flag" -F "$release_dir/RELEASE.txt" -- "$tag" "$commit"
        printf 'Tag local: %s\n' "$tag"
    fi
    exit 0
fi

[[ -z "$(repo_git status --porcelain)" ]] || fail "Guarda los cambios en Git antes de preparar la release."
commit=$(repo_git rev-parse --verify HEAD)
if repo_git ls-tree -r --name-only "$commit" | grep -Ei '(^|/)(\.env($|\.)|known_hosts($|[./])|id_(rsa|dsa|ecdsa|ed25519)([./]|$))|\.(pem|key|p12|mobileprovision|sqlite3?)$' | grep -Ev '(^|/)\.env\.example$'; then
    fail "El commit contiene archivos locales que deben quedar fuera de la release."
fi
version=$(repo_git show "$commit:$app_directory/control" | sed -n 's/^Version: //p')
valid_version "$version" || fail "Version en control debe tener la forma X.Y.Z."

tag="v$version"
if repo_git show-ref --verify --quiet "refs/tags/$tag"; then
    [[ "$(repo_git rev-parse "$tag^{commit}")" == "$commit" ]] || fail "El tag $tag apunta a otro commit."
fi

output="$root/dist/$tag"
[[ ! -e "$output" ]] || fail "Ya existe $output. Conserva la release o usa una nueva versión."
export SOURCE_DATE_EPOCH="$(repo_git show -s --format=%ct "$commit")"
mkdir "$scratch/source"
repo_git archive --format=tar "$commit" | tar -xf - -C "$scratch/source"
bash "$scratch/source/$app_directory/build.sh"
artifact="${package_id}_${version}_iphoneos-arm.deb"
mkdir -p "$root/dist"
staging=$(mktemp -d "$root/dist/.release.XXXXXXXX")
cp "$scratch/source/$app_directory/artifacts/$artifact" "$staging/"
(
    cd "$staging"
    sha256sum "$artifact" > SHA256SUMS
)
checksum=$(cut -d ' ' -f 1 "$staging/SHA256SUMS")
printf 'Package: %s\nTag: %s\nCommit: %s\nSHA256: %s\n' \
    "$package_id" "$tag" "$commit" "$checksum" > "$staging/RELEASE.txt"
verify_release "$staging"
mv -T -n -- "$staging" "$output"
[[ ! -e "$staging" ]] || fail "$output apareció durante la compilación. No se reemplazó."
printf 'Release preparada en %s\n' "$output"
