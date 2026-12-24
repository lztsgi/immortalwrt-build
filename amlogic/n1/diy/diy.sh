#!/bin/bash
set -euo pipefail

n1="$GITHUB_WORKSPACE/amlogic/n1"
cd "$GITHUB_WORKSPACE/openwrt"

# 仅生成打包脚本所需的 tar.gz。
sed -i -E '/^CONFIG_TARGET_ROOTFS_(EXT4FS|SQUASHFS|INITRAMFS|CPIOGZ|TARGZ)=/d' .config
echo 'CONFIG_TARGET_ROOTFS_TARGZ=y' >> .config
cp -a "$n1/files" overlay
chmod 755 overlay/etc/uci-defaults/*
chmod 600 overlay/etc/crontabs/root overlay/etc/config/wireless

# 由 ImageBuilder 将本地 APK 编入签名索引。使用与 ophub 主分支一致的 JS 版。
release=$(gh api repos/ophub/luci-app-amlogic/releases/latest)
if [[ $(jq -r .tag_name <<< "$release") != *-js ]]; then
    release=$(gh api repos/ophub/luci-app-amlogic/releases --jq \
        'first(.[] | select(.prerelease == false and (.tag_name | endswith("-js"))))')
fi
for pkg in luci-app-amlogic luci-i18n-amlogic-zh-cn; do
    url=$(jq -er --arg prefix "$pkg-" '
        [.assets[] | select(.name | startswith($prefix) and endswith(".apk"))]
        | if length == 1 then .[0].browser_download_url else error($prefix + "expected one APK") end
    ' <<< "$release")
    # GitHub 将 APK 版本中的 ~ 替换为点，恢复索引所需的文件名。
    name=$(sed -E 's/\.([[:xdigit:]]{7}\.apk)$/~\1/' <<< "${url##*/}")
    curl -fsSL --retry 3 "$url" -o "packages/$name"
done

# default-settings 依赖 luci，仅用 -luci-app-attendedsysupgrade 无法移除传递依赖。
# 重建与源码版相同的 luci 元包，保留 luci-light、软件包管理器和默认主题。
version=${RELEASE_TAG#v}-r1
mkdir luci-meta
staging_dir/host/bin/apk mkpkg --info name:luci --info "version:$version" \
    --info arch:noarch --info 'depends:luci-light luci-app-package-manager' \
    --files luci-meta --output "packages/luci-$version.apk"

# 在 APK 解包后、合并 FILES 前打补丁。任一步失败都会终止 make。
cat >> Makefile <<'MAKE'

prepare_rootfs: n1-luci
n1-luci:
	install -Dm755 $(TARGET_DIR)/usr/share/rpcd/ucode/luci $(USER_FILES)/usr/share/rpcd/ucode/luci
	patch -f --no-backup-if-mismatch $(USER_FILES)/usr/share/rpcd/ucode/luci < $(GITHUB_WORKSPACE)/amlogic/n1/diy/luci.patch
MAKE

mapfile -t packages < <(sed -nE 's/^CONFIG_PACKAGE_(.+)=y$/\1/p; s/^CONFIG_PACKAGE_(.+)=n$/-\1/p' "$n1/.config")
packages+=(-ppp-mod-pppoe -luci-app-attendedsysupgrade -luci-i18n-attendedsysupgrade-zh-cn
           luci-i18n-base-zh-cn luci-i18n-firewall-zh-cn luci-i18n-package-manager-zh-cn
           luci-theme-bootstrap luci-i18n-amlogic-zh-cn)
if [[ ${NIKKI_ENABLED:-1} == 1 ]]; then
    "$GITHUB_WORKSPACE/rockchip/r3s/feeds/nikki.sh" "${RELEASE_TAG#v}" "$PWD" "$PWD/overlay"
    packages+=(nikki luci-app-nikki luci-i18n-nikki-zh-cn mihomo-meta -mihomo-alpha)
fi
make image PROFILE=generic PACKAGES="${packages[*]} luci~$version" FILES="$PWD/overlay"

awk '$2 == "-" {print $1}' bin/targets/armsr/armv8/*.manifest > installed.txt
for pkg in "${packages[@]}"; do
    if [[ $pkg == -* ]]; then
        if grep -Fxq -- "${pkg#-}" installed.txt; then
            echo "::error::Unexpected package: ${pkg#-}"
            exit 1
        fi
    elif ! grep -Fxq -- "$pkg" installed.txt; then
        echo "::error::Missing package: $pkg"
        exit 1
    fi
done
