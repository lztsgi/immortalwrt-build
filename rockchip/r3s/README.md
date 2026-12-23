# NanoPi R3S 主路由

本固件适用于搭载 Rockchip RK356X 的 NanoPi R3S。

### 🚀 首次启动

* **Rootfs** 分区默认为 **2048 MiB**。手动运行构建工作流时可通过 `rootfs_size` 输入调整大小。
* **网络**默认使用 `eth0` 作为 WAN，通过 DHCP 获取地址。`eth1` 接入 `br-lan`，LAN 地址为 `192.168.10.1/24`，LAN DHCP 服务已启用。
* **升级保护**由 preinit 在生成默认网络配置前检查 `/etc/config/network`。只有缺少该文件时才标记为全新安装并初始化网络。
* **BBR** 通过 `/etc/sysctl.d/99-bbr.conf` 启用，默认队列规则为 `fq`。

### 🛠️ 自定义与维护路径

* 预装软件包及内核模块见 [R3S 构建配置](.config)。
* 默认网口、LAN 地址及 BBR 设置见 [初始化脚本](initialization.sh)。
* 构建参数及 preinit 钩子见 [R3S 工作流](../../.github/workflows/R3S.yml)。
