# NanoPi R3S 主路由

适用于搭载 Rockchip RK3566 的 NanoPi R3S。默认使用官方最新稳定版 ImmortalWrt 的 ImageBuilder，提供 SquashFS 和 ext4 两种 sysupgrade 镜像。构建默认根分区为 **2048 MiB**，手动构建时可用 `rootfs_size` 调整。 [构建工作流](../../.github/workflows/R3S.yml)

## 首次启动

- **登录**。账号为 `root`，初始无密码。首次登录后请设置密码。
- **网络**。`eth0` 为 WAN，通过 DHCP 获取地址。`eth1` 加入 `br-lan`，LAN 地址为 `192.168.10.1/24`，启用 DHCP 服务。能读取硬件序列号时，WAN 和 LAN 分别使用由序列号生成的固定 MAC 地址。
- **安全提醒**。全新安装时 WAN 入站默认为 `ACCEPT`。用作主路由时，请在接入光猫或公网前设置管理密码，并将 WAN 入站改为 `REJECT`。保留配置升级会沿用原有网络、DHCP 和防火墙设置。
- **BBR 与 Nikki**。队列规则为 `fq`，拥塞控制为 BBR。Nikki 随镜像安装，并保留签名 APK 软件源和公钥。 [BBR 配置](files/etc/sysctl.d/99-bbr.conf) · [Nikki 软件包清单](packages-nikki.txt)

## 配置与维护

- 修改固件版本或默认根分区大小。 [构建配置](build.env)
- 调整官方默认清单之外的软件包。 [基础软件包清单](packages-main.txt)
- 调整全新安装时的网络设置。 [预初始化钩子](files/lib/preinit/81_r3s_detect_fresh) · [首次启动脚本](files/etc/uci-defaults/99-network-init)
