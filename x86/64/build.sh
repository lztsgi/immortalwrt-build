#!/usr/bin/env bash
set -Eeuo pipefail
trap 'echo "x86/64 build failed at line $LINENO: $BASH_COMMAND" >&2' ERR

die() {
    echo "x86/64 build: $*" >&2
    exit 1
}

config_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
repo_dir=$(git -C "$config_dir" rev-parse --show-toplevel)
version_override=${IMMORTALWRT_VERSION-}
rootfs_override=${ROOTFS_PARTSIZE-}
kernel_override=${KERNEL_PARTSIZE-}
source "$config_dir/build.env"
IMMORTALWRT_VERSION=${version_override:-$IMMORTALWRT_VERSION}
ROOTFS_PARTSIZE=${rootfs_override:-$ROOTFS_PARTSIZE}
KERNEL_PARTSIZE=${kernel_override:-$KERNEL_PARTSIZE}
for setting in ROOTFS_PARTSIZE KERNEL_PARTSIZE; do
    [[ ${!setting} =~ ^[1-9][0-9]*$ ]] || die "$setting must be a positive integer in MiB"
done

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

main_list="$artifact_dir/packages-user-main.txt"
nikki_list="$artifact_dir/packages-user-nikki.txt"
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

python3 - "$PROFILE" profiles.json "$artifact_dir/packages-default.txt" <<'PY'
import json
import sys
from pathlib import Path

profile, profiles_path, output = sys.argv[1:]
data = json.loads(Path(profiles_path).read_text())
packages = data["default_packages"] + data["profiles"][profile]["device_packages"]
Path(output).write_text("".join(f"{name}\n" for name in dict.fromkeys(packages)))
PY

cd "$builder_name"
for config in ISO_IMAGES QCOW2_IMAGES VDI_IMAGES VMDK_IMAGES VHDX_IMAGES \
    TARGET_ROOTFS_EXT4FS GRUB_IMAGES TARGET_ROOTFS_SQUASHFS TARGET_ROOTFS_TARGZ \
    GRUB_EFI_IMAGES TARGET_KERNEL_PARTSIZE TARGET_ROOTFS_PARTSIZE; do
    sed -i "/^CONFIG_${config}=/d; /^# CONFIG_${config} is not set$/d" .config
done
cat >> .config <<EOF_CONFIG
# CONFIG_ISO_IMAGES is not set
# CONFIG_QCOW2_IMAGES is not set
# CONFIG_VDI_IMAGES is not set
# CONFIG_VMDK_IMAGES is not set
# CONFIG_VHDX_IMAGES is not set
# CONFIG_TARGET_ROOTFS_EXT4FS is not set
# CONFIG_GRUB_IMAGES is not set
CONFIG_TARGET_ROOTFS_SQUASHFS=y
CONFIG_TARGET_ROOTFS_TARGZ=y
CONFIG_GRUB_EFI_IMAGES=y
CONFIG_TARGET_KERNEL_PARTSIZE=$KERNEL_PARTSIZE
CONFIG_TARGET_ROOTFS_PARTSIZE=$ROOTFS_PARTSIZE
EOF_CONFIG

if [[ -s $nikki_list ]]; then
    "$config_dir/feeds/nikki.sh" "$IMMORTALWRT_VERSION" "$PWD" "$files"
fi

make image PROFILE="$PROFILE" PACKAGES="$packages" FILES="$files" ROOTFS_PARTSIZE="$ROOTFS_PARTSIZE"

prefix="bin/targets/$TARGET/$SUBTARGET/immortalwrt-$IMMORTALWRT_VERSION-$TARGET-$SUBTARGET-$PROFILE"
rootfs="$prefix-targz-rootfs.tar.gz"
disk="$prefix-squashfs-combined-efi.img.gz"
manifest="$prefix.manifest"
for file in "$rootfs" "$disk" "$manifest"; do
    [[ -s $file ]] || die "missing or empty build artifact: $file"
    cp -- "$file" "$artifact_dir/"
done

rootfs_dir="$work_dir/rootfs"
mkdir "$rootfs_dir"
tar -xzf "$rootfs" -C "$rootfs_dir" --no-same-owner
[[ -x $rootfs_dir/sbin/init ]] || die 'rootfs is missing executable /sbin/init'
[[ -x $rootfs_dir/www/cgi-bin/luci ]] || die 'rootfs is missing LuCI'
bbr=etc/sysctl.d/99-bbr.conf
cmp "$config_dir/files/$bbr" "$rootfs_dir/$bbr" || die "rootfs is missing the expected /$bbr"
grep -Fxq 'net.core.default_qdisc=fq' "$rootfs_dir/$bbr" || die 'rootfs is missing the fq setting'
grep -Fxq 'net.ipv4.tcp_congestion_control=bbr' "$rootfs_dir/$bbr" || die 'rootfs is missing the BBR setting'
x86_network_init=etc/uci-defaults/99-x86-network-init
[[ -x $rootfs_dir/$x86_network_init ]] || die "rootfs is missing executable /$x86_network_init"
cmp "$config_dir/files/$x86_network_init" "$rootfs_dir/$x86_network_init" ||
    die "rootfs is missing the expected /$x86_network_init"
x86_preinit=lib/preinit/81_x86_detect_fresh
cmp "$config_dir/files/$x86_preinit" "$rootfs_dir/$x86_preinit" ||
    die "rootfs is missing the expected /$x86_preinit"

if [[ -s $nikki_list ]]; then
    [[ -x $rootfs_dir/etc/init.d/nikki ]] || die 'rootfs is missing the Nikki service'
    [[ -x $rootfs_dir/usr/libexec/mihomo ]] || die 'rootfs is missing the Mihomo executable'
    for file in etc/apk/keys/nikki.pem etc/apk/repositories.d/customfeeds.list; do
        cmp "$files/$file" "$rootfs_dir/$file" || die "rootfs is missing the expected /$file"
    done
fi
echo 'Rootfs verification passed.'

gzip -dc "$disk" > "$work_dir/disk.img"
sfdisk --json "$work_dir/disk.img" > "$work_dir/partitions.json"
python3 - "$work_dir/partitions.json" "$KERNEL_PARTSIZE" "$ROOTFS_PARTSIZE" <<'PY'
import json
import sys
from pathlib import Path

table = json.loads(Path(sys.argv[1]).read_text())["partitiontable"]
if table["label"] != "gpt" or table["unit"] != "sectors":
    sys.exit("Expected a GPT partition table in sectors")
partitions = {p["node"]: p["size"] for p in table["partitions"]}
for number, size in enumerate(map(int, sys.argv[2:]), start=1):
    sectors = partitions.get(f'{table["device"]}{number}')
    if sectors is None:
        sys.exit(f"GPT partition {number} is missing")
    actual = sectors * table["sectorsize"]
    if actual != size * 1024**2:
        sys.exit(f"GPT partition {number} is {actual} bytes, expected {size} MiB")
    print(f"GPT partition {number}: {size} MiB")
PY

awk '$2 == "-" {print $1}' "$manifest" > "$work_dir/installed.txt"
while IFS= read -r package; do
    if [[ $package == -* ]]; then
        excluded=${package#-}
        ! grep -Fxq -- "$excluded" "$work_dir/installed.txt" || die "manifest contains excluded package $excluded"
    else
        grep -Fxq -- "$package" "$work_dir/installed.txt" || die "manifest is missing $package"
    fi
done < <(cat "$main_list" "$nikki_list")
if [[ -s $nikki_list ]]; then
    grep -Fxq nikki "$work_dir/installed.txt" || die 'manifest is missing nikki'
    # The upstream feed provides mihomo through mihomo-meta or mihomo-alpha.
    grep -Exq 'mihomo(-meta|-alpha)?' "$work_dir/installed.txt" || die 'manifest is missing a Mihomo provider'
fi
if grep -Exq 'luci-theme-argon|luci-app-argon-config' "$work_dir/installed.txt"; then
    die 'manifest contains an Argon package'
fi
echo 'Manifest verification passed.'

build_commit=$(git -C "$repo_dir" rev-parse HEAD)
build_timestamp=$(date -u +'%Y-%m-%dT%H:%M:%SZ')
worktree_status=$(git -C "$repo_dir" status --porcelain)
cat > "$artifact_dir/build-info.txt" <<EOF_INFO
IMMORTALWRT_VERSION=$IMMORTALWRT_VERSION
COMMIT=$build_commit
WORKTREE=$([[ -n $worktree_status ]] && echo dirty || echo clean)
KERNEL_PARTSIZE=$KERNEL_PARTSIZE
ROOTFS_PARTSIZE=$ROOTFS_PARTSIZE
BUILD_TIMESTAMP=$build_timestamp
EOF_INFO

cd "$artifact_dir"
sha256sum -- ./* > sha256sums
cp -- ./* "$output_dir/"
cd "$output_dir"
sha256sum --strict -c sha256sums
echo "Verified artifacts: $output_dir"
