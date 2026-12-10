#!/bin/sh

sb_read() {
	[ -r "$1" ] && head -n 1 "$1" 2>/dev/null
}

sb_detect() {
	ARCH="$(uname -m 2>/dev/null)"
	KERNEL="$(uname -r 2>/dev/null)"
	RELEASE="$(. /etc/openwrt_release 2>/dev/null; echo "${DISTRIB_RELEASE:-未知}")"
	TARGET="$(. /etc/openwrt_release 2>/dev/null; echo "${DISTRIB_TARGET:-未知}")"
	BOARD="$(sb_read /tmp/sysinfo/model)"
	[ -n "$BOARD" ] || BOARD="未知"
	CPU_MODEL="$(awk -F: '/model name|Hardware|Processor/ {sub(/^[ \t]+/,"",$2); print $2; exit}' /proc/cpuinfo 2>/dev/null)"
	if [ -z "$CPU_MODEL" ] && [ -r /proc/device-tree/model ]; then
		CPU_MODEL="$(tr -d '\000' < /proc/device-tree/model 2>/dev/null)"
	fi
	[ -n "$CPU_MODEL" ] || CPU_MODEL="未知"
	CPU_COUNT="$(grep -c '^processor' /proc/cpuinfo 2>/dev/null)"
	[ -n "$CPU_COUNT" ] && [ "$CPU_COUNT" -gt 0 ] 2>/dev/null || CPU_COUNT=1
	MEM_TOTAL="$(awk '/MemTotal:/ {print $2; exit}' /proc/meminfo 2>/dev/null)"
	[ -n "$MEM_TOTAL" ] || MEM_TOTAL=0
	MEM_TOTAL_MB=$((MEM_TOTAL / 1024))
	VIRT="物理机或未知环境"
	if grep -qiE 'lxc|container' /proc/1/cgroup 2>/dev/null || [ -e /.dockerenv ]; then
		VIRT="容器环境"
	elif grep -qiE 'QEMU|KVM|VMware|VirtualBox|Hyper-V|Xen' /proc/cpuinfo 2>/dev/null; then
		VIRT="虚拟机环境"
	elif [ -r /sys/hypervisor/type ]; then
		VIRT="虚拟机环境"
	fi
	DMI_VENDOR="$(sb_read /sys/class/dmi/id/sys_vendor)"
	DMI_PRODUCT="$(sb_read /sys/class/dmi/id/product_name)"
	[ -n "$DMI_VENDOR" ] || DMI_VENDOR="未知"
	[ -n "$DMI_PRODUCT" ] || DMI_PRODUCT="未知"
	NET_IFACES="$(ls /sys/class/net 2>/dev/null | tr '\n' ' ')"
	[ -n "$NET_IFACES" ] || NET_IFACES="未检测到"
	NET_DRIVERS=""
	for iface in $NET_IFACES; do
		driver="$(readlink "/sys/class/net/$iface/device/driver" 2>/dev/null)"
		[ -n "$driver" ] || driver="未知"
		driver="${driver##*/}"
		NET_DRIVERS="$NET_DRIVERS $iface:$driver"
	done
	[ -r /proc/sys/net/ipv4/tcp_congestion_control ] && TCP_CC="$(cat /proc/sys/net/ipv4/tcp_congestion_control)" || TCP_CC="不可用"
	[ -r /proc/sys/net/ipv4/tcp_available_congestion_control ] && TCP_CC_AVAILABLE="$(cat /proc/sys/net/ipv4/tcp_available_congestion_control)" || TCP_CC_AVAILABLE="未知"
	export ARCH KERNEL RELEASE TARGET BOARD CPU_MODEL CPU_COUNT MEM_TOTAL MEM_TOTAL_MB VIRT DMI_VENDOR DMI_PRODUCT NET_IFACES NET_DRIVERS TCP_CC TCP_CC_AVAILABLE
}

sb_status() {
	printf '系统架构：%s\n' "$ARCH"
	printf '内核版本：%s\n' "$KERNEL"
	printf 'OpenWrt 版本：%s\n' "$RELEASE"
	printf '固件目标：%s\n' "$TARGET"
	printf '设备型号：%s\n' "$BOARD"
	printf '处理器型号：%s\n' "$CPU_MODEL"
	printf '处理器核心数：%s\n' "$CPU_COUNT"
	printf '物理内存：%s MB\n' "$MEM_TOTAL_MB"
	printf '运行环境：%s\n' "$VIRT"
	printf 'DMI 制造商：%s\n' "$DMI_VENDOR"
	printf 'DMI 产品型号：%s\n' "$DMI_PRODUCT"
	printf '网络接口：%s\n' "$NET_IFACES"
	printf '网卡驱动：%s\n' "${NET_DRIVERS# }"
	printf '当前 TCP 拥塞控制：%s\n' "$TCP_CC"
	printf '内核可用拥塞控制算法：%s\n' "$TCP_CC_AVAILABLE"
}
