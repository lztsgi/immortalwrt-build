# ImmortalWrt 固件自动构建

个人独立维护的 ImmortalWrt / OpenWrt 固件构建仓库。三个设备的 GitHub Actions 工作流均位于默认分支 `master`。 [固件下载](https://github.com/lztsgi/immortalwrt-build/releases)

## x86/64（主力平台）

默认使用官方最新稳定版 ImmortalWrt 的 ImageBuilder（`IMMORTALWRT_VERSION=latest`）。UEFI 镜像默认启动分区为 **64 MiB**，根分区为 **1024 MiB**。 [构建配置](x86/64/build.env) · [构建工作流](.github/workflows/X86.yml)

| 用途 | 发布附件 |
| --- | --- |
| Proxmox VE（PVE）LXC 容器 | `*-generic-targz-rootfs.tar.gz` |
| x86/64 UEFI 虚拟机或实体机 | `*-generic-squashfs-combined-efi.img.gz` |

- **软件包**。基础镜像包含 BBR、流量调度、nftables、透明代理、Docker 所需网络与存储、常用文件系统、USB 和 WireGuard 的内核模块。可按需用 `apk add` 安装 `dockerd`、`samba4-server` 和 `qemu-ga`。 [基础软件包清单](x86/64/packages-main.txt)
- **Nikki**。启用时，镜像内保留签名软件源和公钥，便于后续更新。清空清单或注释所有软件包即可停用。 [Nikki 软件包清单](x86/64/packages-nikki.txt)
- **定时构建**。北京时间每月 1 日和 16 日 08:17 运行，软件包清单摘要与上次发布相同时跳过发布，保留最近三次 x86/64 发布。
- **首次启动**。单网口模式下 LAN 通过 DHCP 获取地址，并关闭 LAN 的 DHCP 和路由通告服务。多网口模式下，按名称排序后，第一个网口用作 WAN，通过 DHCP 获取地址。其余网口加入 LAN，地址为 `192.168.10.1`，启用 DHCPv4。UEFI 启动时，仅在预初始化阶段确认是全新安装后才配置网络。LXC 会跳过已初始化、从 sysupgrade 备份恢复、LAN 使用 DHCP 或自定义地址、WAN 使用 PPPoE 的配置。
- **非特权 LXC**。x86/64 镜像排除 `procd-ujail`，避免嵌套隔离环境因无法挂载 `/dev/urandom` 而使 `dnsmasq` 启动失败。

### 部署、升级与回退

- **PVE LXC**。上传模板，使用 `--ostype unmanaged` 创建容器。根文件系统建议分配 **1 GiB**，仅在需要额外存放本地数据或容器时增大。由宿主机加载所需内核模块，Nikki 的 TUN 模式还需提供 `/dev/net/tun`。升级时停机备份，用新模板重建容器并恢复配置。保留旧容器或 PVE 备份以便回退。
- **x86 UEFI**。解压镜像后导入 UEFI 虚拟机或写入实体机系统盘。根分区大小由 `ROOTFS_PARTSIZE` 在构建时固定。数据请存放在独立磁盘，避免在系统盘增设第三个数据分区。分区布局相同时可用 LuCI 升级。升级前导出系统配置，单独备份 Nikki 数据（含 `/etc/nikki/`），并确认备份大小和可用空间。保留旧固件及磁盘备份或虚拟机快照以便回退。更改分区布局时重新刷写并恢复备份。
- **PVE 验证**。LXC 模板已通过离线检查，容器创建和启动请在目标宿主机确认。UEFI 虚拟机运行及 Nikki 实际流量转发仍待验证。

## NanoPi R3S

Rockchip RK356X 主路由固件。 [设备说明](rockchip/r3s) · [构建工作流](.github/workflows/R3S.yml)

## 斐讯 N1

Amlogic 旁路网关固件，采用独立打包流程。 [设备说明](amlogic/n1/README.md) · [构建工作流](.github/workflows/N1.yml)

## 参考与致谢

- 原始上游仓库 [nantayo/N1-OpenWrt](https://github.com/nantayo/N1-OpenWrt)
- 固件源码与 ImageBuilder [immortalwrt/immortalwrt](https://github.com/immortalwrt/immortalwrt)
- Nikki 软件包与签名软件源 [nikkinikki-org/OpenWrt-nikki](https://github.com/nikkinikki-org/OpenWrt-nikki)
