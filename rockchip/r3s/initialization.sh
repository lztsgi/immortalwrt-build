#!/bin/sh

# =========================================================
# R3S first boot initialization
# - Fixed two-port layout: eth0 = WAN, eth1 = LAN
# - Optional WAN PPPoE
# - Optional LAN DHCP server
# - BBR enabled by default when kmod-tcp-bbr is built in
# =========================================================


# ================= Custom settings =================

WAN_IFACE="eth0"
LAN_IFACE="eth1"

# 0 = WAN DHCP
# 1 = WAN PPPoE
ENABLE_PPPOE=0

# Used only when ENABLE_PPPOE=1
PPPOE_USER="<PLACEHOLDER_USER>"
PPPOE_PASS="<PLACEHOLDER_PASS>"

LAN_IP="192.168.10.1"
LAN_NETMASK="255.255.255.0"

# 0 = disable LAN DHCP server
# 1 = enable LAN DHCP server
ENABLE_DHCP_SERVER=1


# ================= Network =================

if [ -f /tmp/.r3s_fresh_install ]; then
    bridge=$(uci -q show network | awk -F= '
        $2 == "device" { devices[$1] = 1 }
        $2 == "\047br-lan\047" && sub(/\.name$/, "", $1) && ($1 in devices) {
            print $1
            exit
        }
    ')
    if [ -z "$bridge" ]; then
        section=$(uci add network device) || exit 1
        bridge="network.$section"
    fi
    uci set "$bridge.name=br-lan" || exit 1
    uci set "$bridge.type=bridge" || exit 1
    uci -q delete "$bridge.ports"
    uci add_list "$bridge.ports=$LAN_IFACE" || exit 1

    uci -q delete network.wan6
    uci set network.wan=interface || exit 1
    uci -q delete network.wan.ifname
    uci -q delete network.wan.type
    uci -q delete network.wan.macaddr
    uci set network.wan.device="$WAN_IFACE" || exit 1

    if [ "$ENABLE_PPPOE" -eq 1 ]; then
        uci set network.wan.proto='pppoe' || exit 1
        uci set network.wan.username="$PPPOE_USER" || exit 1
        uci set network.wan.password="$PPPOE_PASS" || exit 1
        uci set network.wan.peerdns='1' || exit 1
        uci set network.wan.defaultroute='1' || exit 1
    else
        uci set network.wan.proto='dhcp' || exit 1
        uci -q delete network.wan.username
        uci -q delete network.wan.password
    fi

    uci set network.lan=interface || exit 1
    uci -q delete network.lan.ifname
    uci -q delete network.lan.type
    uci -q delete network.lan.macaddr
    uci set network.lan.device='br-lan' || exit 1
    uci set network.lan.proto='static' || exit 1
    uci set network.lan.ipaddr="$LAN_IP" || exit 1
    uci set network.lan.netmask="$LAN_NETMASK" || exit 1

    if [ "$ENABLE_DHCP_SERVER" -eq 1 ]; then
        uci set dhcp.lan.ignore='0' || exit 1
    else
        uci set dhcp.lan.ignore='1' || exit 1
        uci set dhcp.lan.dhcpv6='disabled' || exit 1
        uci set dhcp.lan.ra='disabled' || exit 1
    fi

    # 首次全新安装默认放行 WAN 入站，方便接在上级路由下通过 WAN 口初始化配置。
    # 若作为主路由直连光猫/公网，请立即改密码并将 WAN 区域入站改回 REJECT。
    wan_zone=$(uci -q show firewall | awk -F= '
        $2 == "zone" { zones[$1] = 1 }
        $2 == "\047wan\047" && sub(/\.name$/, "", $1) && ($1 in zones) {
            print $1
            exit
        }
    ')
    if [ -n "$wan_zone" ]; then
        uci set "$wan_zone.input=ACCEPT" || exit 1
    fi

    uci commit network && uci commit dhcp && uci commit firewall || exit 1
    rm -f /tmp/.r3s_fresh_install
fi


# ================= System tweaks =================

if [ -z "$(uci -q get 'system.@system[0].cronloglevel')" ]; then
    uci set 'system.@system[0].cronloglevel=9' || exit 1
    uci commit system || exit 1
fi

# Older images appended these defaults to sysctl.conf, which is loaded last.
if grep -Fxq 'net.core.default_qdisc=fq_codel' /etc/sysctl.conf 2>/dev/null &&
   grep -Fxq 'net.ipv4.tcp_congestion_control=bbr' /etc/sysctl.conf; then
    sed -i -e '/^net\.core\.default_qdisc=fq_codel$/d' \
           -e '/^net\.ipv4\.tcp_congestion_control=bbr$/d' /etc/sysctl.conf
fi

# kmod-tcp-bbr loads the module. Apply our pacing queue after 12-tcp-bbr.conf.
cat > /etc/sysctl.d/99-bbr.conf <<'EOF'
net.core.default_qdisc=fq
net.ipv4.tcp_congestion_control=bbr
EOF
sysctl -p /etc/sysctl.d/99-bbr.conf >/dev/null


exit 0
