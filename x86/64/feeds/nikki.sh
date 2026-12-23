#!/usr/bin/env bash
set -euo pipefail

version=$1
imagebuilder=$2
files=$3
branch="openwrt-${version%.*}"
arch=x86_64
base_url=https://nikkinikki.pages.dev
feed="$base_url/$branch/$arch/nikki/packages.adb"

grep -qx 'CONFIG_SIGNATURE_CHECK=y' "$imagebuilder/.config" || {
    echo 'ImageBuilder APK signature verification must be enabled for Nikki.' >&2
    exit 1
}

mkdir -p "$imagebuilder/keys" "$files/etc/apk/keys" "$files/etc/apk/repositories.d"
curl -fLsS --retry 3 "$base_url/public-key.pem" -o "$imagebuilder/keys/nikki.pem"
install -m 644 "$imagebuilder/keys/nikki.pem" "$files/etc/apk/keys/nikki.pem"

for repositories in "$imagebuilder/repositories" "$files/etc/apk/repositories.d/customfeeds.list"; do
    touch "$repositories"
    sed -i '\|^[[:space:]]*\([^[:space:]#]*[[:space:]]\+\)\?https://nikkinikki\.pages\.dev/|d' "$repositories"
    printf '\n%s\n' "$feed" >> "$repositories"
done
