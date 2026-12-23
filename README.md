# ImmortalWrt firmware builds

An independent personal repository that builds ImmortalWrt / OpenWrt firmware with GitHub Actions. All three device workflows run from the default `master` branch. Download builds from [Releases](https://github.com/lztsgi/immortalwrt-build/releases).

## x86/64 (primary target)

The x86/64 workflow uses ImageBuilder for the latest official ImmortalWrt stable release (`IMMORTALWRT_VERSION=latest`). The UEFI image defaults to a **64 MiB boot partition** and a **1024 MiB rootfs partition**. [Build defaults](x86/64/build.env) · [GitHub Actions workflow](.github/workflows/X86.yml)

| Deployment | Release asset |
| --- | --- |
| Proxmox VE (PVE) LXC | `*-generic-targz-rootfs.tar.gz` |
| x86/64 UEFI VM or bare metal | `*-generic-squashfs-combined-efi.img.gz` |

- **Base packages** include kernel modules for BBR and traffic scheduling, nftables and transparent proxying (TPROXY/TUN), Docker networking and storage, Btrfs, XFS, CIFS, NFS, USB, and WireGuard. Install userspace apps such as `dockerd`, `samba4-server`, and `qemu-ga` on demand with `apk add`. [Main package list](x86/64/packages-main.txt)
- **Nikki** has a separate package list. When enabled, the image retains the signed APK feed and its public key for updates. Comment out or remove all package entries to disable the feed and its packages. [Nikki package list](x86/64/packages-nikki.txt)
- **Scheduled builds** run on the 1st and 16th of each month at 08:17 China Standard Time (UTC+8). A scheduled build skips publication when its package manifest matches the latest x86/64 release. The workflow keeps the latest three x86/64 releases.
- **First boot**. With one NIC, LAN is a DHCP client and LAN DHCP serving and router advertisements are disabled. With multiple NICs, the first sorted NIC is a DHCP WAN and the remaining ports form LAN at `192.168.10.1` with DHCPv4 enabled. On native boots, initialization requires a fresh-install marker from preinit. The LXC fallback skips initialized installations, sysupgrade backups, and configurations with a DHCP LAN, a custom LAN address, or a PPPoE WAN.
- **Unprivileged PVE LXC**. The x86/64 package list excludes `procd-ujail` with `-procd-ujail` so `dnsmasq` can serve DNS on port 53 without the nested jail's `/dev/urandom` mount failure.

### Deploy, upgrade, and roll back

- **PVE LXC**. Import the tarball as a container template, create the container with `--ostype unmanaged`, and allocate **1 GiB** for the LXC rootfs in PVE, matching the default **1024 MiB** UEFI rootfs. Use a larger rootfs only if you plan to store extra local data or containers. LXC shares the host kernel, so load any required modules on the PVE host and expose devices such as `/dev/net/tun` if needed. For upgrades, use cold migration. Stop and back up the old container, create a replacement from the new template, and restore its configuration. Keep the old container stopped or retain its PVE backup for rollback. Reserve LuCI flashing for UEFI images.
- **x86/64 UEFI**. Decompress and import the raw disk image into a UEFI VM or write it to the target disk on bare metal. Use LuCI sysupgrade with an image that matches the current partition layout. `ROOTFS_PARTSIZE` is fixed at build time. Keep data on a separate disk and avoid adding a third data partition to the system disk. Before upgrading, export the system configuration, back up Nikki data separately (including `/etc/nikki/`), and check the Nikki archive size and available space. Keep a VM snapshot or a disk backup and the previous image for rollback. For a partition layout change, reflash and restore from backup.
- **PVE verification**. The LXC tarball passed offline rootfs checks. Confirm container creation and boot on your PVE host. UEFI VM runtime and Nikki live forwarding remain pending user verification.

## NanoPi R3S

Rockchip ARM64 firmware with its own build configuration and release workflow. [Device files](armsr/armv8/R3S) · [Workflow](.github/workflows/R3S.yml)

## Phicomm N1

Amlogic ARM64 firmware for a bypass gateway, with its own packaging and release workflow. [Device files and setup notes](armsr/armv8/N1/README.md) · [Workflow](.github/workflows/N1.yml)

## References / Credits

- Original upstream repository. [nantayo/N1-OpenWrt](https://github.com/nantayo/N1-OpenWrt)
- Firmware source and ImageBuilder. [immortalwrt/immortalwrt](https://github.com/immortalwrt/immortalwrt)
- Nikki packages and signed APK feed. [nikkinikki-org/OpenWrt-nikki](https://github.com/nikkinikki-org/OpenWrt-nikki)
