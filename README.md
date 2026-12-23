# ImmortalWrt 固件自动构建

个人独立维护的 ImmortalWrt 固件自动构建仓库，三个设备各自独立编译发布，均托管在 `master` 分支。

👉 前往 **[Releases 下载页](https://github.com/lztsgi/immortalwrt-build/releases)** 获取最新固件。

---

## 一、x86/64（主力平台）

基于官方最新稳定版 ImageBuilder 自动构建（默认跟随官方最新正式版，手动触发时可自定义版本号和根分区大小）。

- 配置文件：[x86/64/build.env](x86/64/build.env) · [基础包清单](x86/64/packages-main.txt) · [Nikki 清单](x86/64/packages-nikki.txt) · [构建工作流](.github/workflows/X86.yml)

### 1. 下载哪个文件？

| 使用场景 | 下载文件 | 默认容量 |
| --- | --- | --- |
| **PVE LXC 容器** | `*-generic-targz-rootfs.tar.gz` | 建容器时自行分配（推荐 **1 GiB**） |
| **PVE 虚拟机 / x86 实体机（UEFI）** | `*-generic-squashfs-combined-efi.img.gz` | 启动分区 **64 MiB** + 根分区 **1024 MiB**（手动构建可改） |

### 2. 预装了什么？

- **底层拓展一步到位**：预装 BBR、流量调度、nftables / 透明代理模块、Docker 所需内核模块、常用文件系统（Btrfs / XFS / CIFS / NFS 等）、USB 与 WireGuard 支持；**默认界面为官方 Bootstrap 皮肤（不含 Argon）**。
- **上层插件按需后装**：`dockerd`、`samba4-server`、`qemu-ga` 等不塞进基础包，装好系统后随时 `apk add` 按需安装。
- **自带 Nikki（Mihomo）**：镜像内已写入签名公钥与软件源，后续可直接在线更新；若不需要，清空或注释 [packages-nikki.txt](x86/64/packages-nikki.txt) 即可。
- **非特权 LXC 友好**：x86/64 镜像排除了 `procd-ujail`，避免在 PVE 非特权容器里导致 `dnsmasq` 崩溃起不来。

### 3. 首次开机默认网络

- **只有 1 个网口（旁路由 / LXC）**：自动由上层路由器 DHCP 分配管理地址，并关闭本机 DHCP 和 IPv6 广播，插网即用不冲突。
- **有 2 个及以上网口（主路由）**：第 1 个网口做 WAN（自动获取 IP），其余网口合并为 LAN（默认地址 **`192.168.10.1`**，开启 DHCP）。
- **升级不覆盖现网**：保留配置升级或恢复备份时会自动跳过初始化，不会冲掉你改好的 IP 和拨号设置。

### 4. 更新与定时发布

- **定时构建**：北京时间每月 **1 日、16 日 08:17** 自动检查构建；包版本没变化时自动跳过，最多保留最近 3 个版本。
- **PVE LXC 更新**：在 PVE 命令行用 `--ostype unmanaged` 创建容器（Nikki TUN 模式需穿透 `/dev/net/tun`）。小更新直接在系统内 `apk upgrade`；跨大版本升级请先备份配置，用新模板建新容器恢复后再切换，**不要在 LuCI 网页刷机**。
- **UEFI 虚拟机 / 实体机更新**：直接在 LuCI「系统 → 备份 / 升级」上传新版 `.img.gz` 并勾选保留配置即可。**不要在系统盘划第 3 个数据分区**（额外数据请单独挂盘），升级前先备份配置并确认 Nikki 缓存不大。

---

## 二、NanoPi R3S

Rockchip RK3566 双网口主路由固件，默认使用官方最新稳定版 ImageBuilder。提供 SquashFS 和 ext4 镜像，根分区默认 **2048 MiB**。镜像预装 Nikki 并保留签名软件源。全新安装时，能读取硬件序列号便生成固定 MAC 地址。用作主路由时，请在接入公网前设置密码，并将 WAN 入站改为 `REJECT`。

- [R3S 设备说明](rockchip/r3s/README.md) · [构建配置](rockchip/r3s/build.env) · [构建工作流](.github/workflows/R3S.yml)

---

## 三、斐讯 N1

Amlogic S905D 单网口旁路网关固件（默认 `br-lan` 从上层 DHCP 获取地址、关闭本机 DHCP、自带 `N1-2.4G` 无线 AP，支持晶晨宝盒更新）。

- [N1 设备说明](amlogic/n1/README.md) · [构建配置](amlogic/n1/.config) · [构建工作流](.github/workflows/N1.yml)

---

## 参考与致谢

- 原始上游仓库：[nantayo/N1-OpenWrt](https://github.com/nantayo/N1-OpenWrt)
- 固件源码与 ImageBuilder：[immortalwrt/immortalwrt](https://github.com/immortalwrt/immortalwrt)
- Nikki 透明代理与签名源：[nikkinikki-org/OpenWrt-nikki](https://github.com/nikkinikki-org/OpenWrt-nikki)
