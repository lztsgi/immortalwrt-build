# 斐讯 N1 旁路网关

本固件每次构建使用 ImmortalWrt 25.12 最新正式版的官方 `armsr/armv8` ImageBuilder 生成 rootfs，由 `unifreq/openwrt_packit` 配合 `ophub/kernel` 的 `6.18.y` 内核打包，用于 ROS 主路由内网。N1 通过 `eth0` 接入主路由，并提供 2.4 GHz 无线接入点。

## 首次启动

* **根分区**大小为 **960 MB**，文件系统为 Btrfs。
* **管理地址**由上游 DHCP 分配给默认 `lan`（`br-lan`）。首次启动时关闭 LAN 的 DHCPv4、DHCPv6 和 RA 服务。
* **固定 MAC** 由[首次启动脚本](files/etc/uci-defaults/99-n1-dhcp-init)动态设置。`br-lan` 优先沿用有效的 `eth0` MAC，否则根据设备序列号生成。两者均不可用时保留默认值。
* **旁路网关设置** 将 dnsmasq 的 `localuse` 和 `dns_redirect` 均设为 `0`，关闭软件和硬件流量卸载（flow offload）。[内核参数](files/etc/sysctl.d/99-n1-side-router.conf)禁止发送 IPv4 ICMP Redirect。
* **初始 Wi-Fi** 已启用，SSID 为 `N1-2.4G`，密码为 `12345678`。AP 绑定到 `lan`，通过 `br-lan` 与 `eth0` 桥接。刷机后可在 LuCI 的「网络 → 无线」中修改 SSID 和密码。

## 预装插件

* **Nikki** 默认预装，包含 LuCI 界面、中文语言包和 Mihomo 正式版（`mihomo-meta`）。将仓库变量 `NIKKI_ENABLED` 设为 `0` 可关闭预装。
* **luci-app-amlogic** 提供固件更新、CPU 调频及文件传输。[插件主页](https://github.com/ophub/luci-app-amlogic)
* **luci-app-diskman** 和中文语言包 `luci-i18n-diskman-zh-cn`，提供中文磁盘与分区管理界面。

## 配置与维护

* [N1 包清单](.config) 由 [diy.sh](diy/diy.sh) 解析，`CONFIG_PACKAGE_*=y` 表示添加，`CONFIG_PACKAGE_*=n` 表示排除。当前配置未预装 PassWall、Podman、Samba4 和 Dockerman 的 LuCI 插件。
* 调整管理地址、网桥或初始 Wi-Fi 请修改 [network](files/etc/config/network) 和 [wireless](files/etc/config/wireless)。
* 调整根分区大小及内核 Wi-Fi 打包开关请修改 [N1 打包脚本](mk_s905d_n1.sh)。
* [diy.sh](diy/diy.sh) 从 ophub Release 引入 Amlogic 插件及中文 APK，在合并 [files](files/) 前对解包后的 LuCI 应用 [补丁](diy/luci.patch)，并校验生成的软件包清单。
