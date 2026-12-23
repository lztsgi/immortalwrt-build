#!/usr/bin/env bash
set -Eeuo pipefail
trap 'echo "R3S 构建 failed at line $LINENO: $BASH_COMMAND" >&2' ERR

die() {
    echo "R3S 构建: $*" >&2
    exit 1
}

config_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
repo_dir=$(git -C "$config_dir" rev-parse --show-toplevel)
version_override=${IMMORTALWRT_VERSION-}
rootfs_override=${ROOTFS_PARTSIZE-}
source "$config_dir/build.env"
IMMORTALWRT_VERSION=${version_override:-$IMMORTALWRT_VERSION}
ROOTFS_PARTSIZE=${rootfs_override:-$ROOTFS_PARTSIZE}
[[ $ROOTFS_PARTSIZE =~ ^[1-9][0-9]*$ ]] || die 'ROOTFS_PARTSIZE 必须为正整数，单位为 MiB。'

[[ $# -le 1 ]] || die "usage: $0 [output-directory]"
output_dir=${1:-$repo_dir/dist}
mkdir -p -- "$output_dir"
output_dir=$(cd -- "$output_dir" && pwd)
[[ -z $(find "$output_dir" -mindepth 1 -maxdepth 1 -print -quit) ]] ||
    die "output directory must be empty: $output_dir"

work_dir=$(mktemp -d)
trap 'rm -rf -- "$work_dir"' EXIT
artifact_dir="$work_dir/artifacts"
files="$work_dir/files"
mkdir -p "$artifact_dir" "$files"
cp -a "$config_dir/files/." "$files/"

package_list() {
    awk '
        { sub(/#.*/, ""); gsub(/^[[:space:]]+|[[:space:]]+$/, "") }
        !NF { next }
        !/^-?[a-zA-Z0-9][a-zA-Z0-9._+-]*$/ {
            printf "%s:%d: expected one package name per line\n", FILENAME, FNR > "/dev/stderr"
            exit 1
        }
        !seen[$0]++ { print }
    ' "$@"
}

main_list="$work_dir/packages-user-main.txt"
nikki_list="$work_dir/packages-user-nikki.txt"
package_list "$config_dir/packages-main.txt" > "$main_list"
package_list "$config_dir/packages-nikki.txt" > "$nikki_list"
packages=$(package_list "$main_list" "$nikki_list" | paste -sd ' ' -)

cd "$work_dir"
if [[ $IMMORTALWRT_VERSION == latest || $IMMORTALWRT_VERSION == stable ]]; then
    IMMORTALWRT_VERSION=$(curl -fLsS --retry 3 https://downloads.immortalwrt.org/.versions.json |
        python3 -c '
import json
import re
import sys

version = json.load(sys.stdin).get("stable_version")
if not isinstance(version, str) or not re.fullmatch(r"[0-9]+\.[0-9]+\.[0-9]+", version):
    sys.exit("stable_version must be an X.Y.Z release")
print(version)
') || die 'could not resolve the official ImmortalWrt stable release'
fi
[[ $IMMORTALWRT_VERSION =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || die 'IMMORTALWRT_VERSION must be latest, stable, or an X.Y.Z release'
base_url="https://downloads.immortalwrt.org/releases/$IMMORTALWRT_VERSION/targets/$TARGET/$SUBTARGET"
builder_name="immortalwrt-imagebuilder-$IMMORTALWRT_VERSION-$TARGET-$SUBTARGET.Linux-x86_64"
archive="$builder_name.tar.zst"
for file in sha256sums profiles.json "$archive"; do
    curl -fLsS --retry 3 "$base_url/$file" -o "$file"
done
for file in "$archive" profiles.json; do
    checksum=$(awk -v file="$file" '
        NF == 2 && ($2 == file || $2 == "*" file) { hash = $1; count++ }
        END { if (count != 1) exit 1; print hash }
    ' sha256sums) || die "expected one official SHA-256 entry for $file"
    [[ $checksum =~ ^[[:xdigit:]]{64}$ ]] || die "invalid official SHA-256 for $file"
    printf '%s  %s\n' "$checksum" "$file" | sha256sum --strict -c -
done
tar --zstd --no-same-owner -xf "$archive"

image_prefix=$(python3 - "$PROFILE" profiles.json <<'PY_PROFILE'
import json
import sys

with open(sys.argv[2]) as profile_file:
    print(json.load(profile_file)["profiles"][sys.argv[1]]["image_prefix"])
PY_PROFILE
)
[[ $image_prefix == "immortalwrt-$IMMORTALWRT_VERSION-$TARGET-$SUBTARGET-$PROFILE" ]] ||
    die "设备镜像前缀与构建配置不符：$image_prefix"

cd "$builder_name"
for config in TARGET_ROOTFS_SQUASHFS TARGET_ROOTFS_EXT4FS TARGET_ROOTFS_PARTSIZE; do
    sed -i "/^CONFIG_${config}=/d; /^# CONFIG_${config} is not set$/d" .config
done
cat >> .config <<EOF_CONFIG
CONFIG_TARGET_ROOTFS_SQUASHFS=y
CONFIG_TARGET_ROOTFS_EXT4FS=y
CONFIG_TARGET_ROOTFS_PARTSIZE=$ROOTFS_PARTSIZE
EOF_CONFIG

nikki_enabled=0
if [[ -s $nikki_list ]]; then
    "$config_dir/feeds/nikki.sh" "$IMMORTALWRT_VERSION" "$PWD" "$files"
    nikki_enabled=1
fi

make image PROFILE="$PROFILE" PACKAGES="$packages" FILES="$files" ROOTFS_PARTSIZE="$ROOTFS_PARTSIZE"

prefix="bin/targets/$TARGET/$SUBTARGET/$image_prefix"
manifest="$prefix.manifest"
for file in "$prefix-squashfs-sysupgrade.img.gz" "$prefix-ext4-sysupgrade.img.gz" "$manifest"; do
    [[ -s $file ]] || die "缺少构建产物或文件为空：$file"
    cp -- "$file" "$artifact_dir/"
done

awk '$2 == "-" {print $1}' "$manifest" > "$work_dir/installed.txt"
while IFS= read -r package; do
    if [[ $package == -* ]]; then
        excluded=${package#-}
        ! grep -Fxq -- "$excluded" "$work_dir/installed.txt" || die "软件包清单包含应排除的软件包：$excluded"
    else
        grep -Fxq -- "$package" "$work_dir/installed.txt" || die "软件包清单缺少：$package"
    fi
done < <(cat "$main_list" "$nikki_list")
if [[ $nikki_enabled == 1 ]]; then
    grep -Fxq nikki "$work_dir/installed.txt" || die '软件包清单缺少 nikki。'
    # Nikki 软件源通过 mihomo-meta 或 mihomo-alpha 提供 mihomo。
    grep -Exq 'mihomo(-meta|-alpha)?' "$work_dir/installed.txt" || die '软件包清单缺少 mihomo。'
fi
grep -Fxq procd-ujail "$work_dir/installed.txt" || die '软件包清单缺少 procd-ujail。'
if grep -Exq 'luci-(theme|app)-argon([.-].*)?' "$work_dir/installed.txt"; then
    die '软件包清单包含 Argon。'
fi
echo '软件包清单校验通过。'

build_commit=$(git -C "$repo_dir" rev-parse HEAD)
build_timestamp=$(date -u +'%Y-%m-%dT%H:%M:%SZ')
worktree_status=$(git -C "$repo_dir" status --porcelain)
cat > "$artifact_dir/build-info.txt" <<EOF_INFO
IMMORTALWRT_VERSION=$IMMORTALWRT_VERSION
COMMIT=$build_commit
WORKTREE=$([[ -n $worktree_status ]] && echo dirty || echo clean)
ROOTFS_PARTSIZE=$ROOTFS_PARTSIZE
NIKKI_ENABLED=$nikki_enabled
BUILD_TIMESTAMP=$build_timestamp
EOF_INFO

cd "$artifact_dir"
sha256sum -- ./* > sha256sums
cp -- ./* "$output_dir/"
cd "$output_dir"
sha256sum --strict -c sha256sums
echo "构建产物校验通过：$output_dir"
