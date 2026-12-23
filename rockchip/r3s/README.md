# NanoPi R3S 主路由

本固件适用于搭载 Rockchip RK356X 的 NanoPi R3S。

## 首次启动

* **根分区**默认为 **2048 MiB**。手动构建时可用 `rootfs_size` 调整。
* **网络**默认使用 `eth0` 作为 WAN，通过 DHCP 获取地址。`eth1` 接入 `br-lan`，LAN 地址为 `192.168.10.1/24`，LAN DHCP 服务已启用。
* **防火墙提醒**：全新刷机首次启动默认放行 **WAN 入站（`ACCEPT`）**，方便接在上级路由下直接从 WAN 口做初始化配置。**若用作主路由直连光猫或公网，请务必立即改密码并将防火墙 WAN 区域入站改回 `REJECT`**（仅在全新安装时生效，保留配置升级不会重新放开）。
* **升级保护**由 preinit 在生成默认网络配置前检查 `/etc/config/network`。只有缺少该文件时才标记为全新安装并初始化网络。
* **BBR** 通过 `/etc/sysctl.d/99-bbr.conf` 启用，默认队列规则为 `fq`。

## 配置与维护

* 预装软件包及内核模块见 [R3S 构建配置](.config)。
* 默认网口、LAN 地址及 BBR 设置见 [初始化脚本](initialization.sh)。
* 构建参数及 preinit 钩子见 [R3S 工作流](../../.github/workflows/R3S.yml)。
