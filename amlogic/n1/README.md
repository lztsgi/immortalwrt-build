# 斐讯 N1 旁路网关

本固件每次构建使用 ImmortalWrt 25.12 最新正式版的官方 `armsr/armv8` ImageBuilder 生成 rootfs，由 `unifreq/openwrt_packit` 配合 `ophub/kernel` 的 `6.18.y` 内核打包，用于 ROS 主路由内网。N1 通过 `eth0` 接入主路由，并提供 2.4 GHz 无线接入点。

## 首次启动

* **根分区**大小为 **960 MB**，文件系统为 Btrfs。
* **管理地址**由上游 DHCP 分配给默认 `lan`（`br-lan`）。首次启动时关闭 LAN 的 DHCPv4、DHCPv6 和 RA 服务。
* **初始 Wi-Fi** 已启用，SSID 为 `N1-2.4G`，密码为 `12345678`。AP 绑定到 `lan`，通过 `br-lan` 与 `eth0` 桥接。刷机后可在 LuCI 的「网络 → 无线」中修改 SSID 和密码。

## 预装插件

* **luci-app-amlogic** 提供固件更新、CPU 调频及文件传输。[插件主页](https://github.com/ophub/luci-app-amlogic)
* **luci-app-diskman** 和中文语言包 `luci-i18n-diskman-zh-cn`，提供中文磁盘与分区管理界面。

## 配置与维护

* 调整预装包及内核模块请修改 [N1 构建配置](.config)。当前配置未预装 PassWall、Podman、Samba4 和 Dockerman 的 LuCI 插件。
* 调整管理地址、网桥或初始 Wi-Fi 请修改 [network](files/etc/config/network) 和 [wireless](files/etc/config/wireless)。
* 调整根分区大小及内核 Wi-Fi 打包开关请修改 [N1 打包脚本](mk_s905d_n1.sh)。
* [diy.sh](diy/diy.sh) 从 ophub Release 引入 Amlogic 插件及中文 APK，在合并 [files](files/) 前对解包后的 LuCI 应用 [补丁](diy/luci.patch)，并校验生成的软件包清单。
