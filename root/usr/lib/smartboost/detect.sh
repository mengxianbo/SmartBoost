#!/bin/sh

sb_read() {
	[ -r "$1" ] && head -n 1 "$1" 2>/dev/null
}

sb_detect() {
	ARCH="$(uname -m 2>/dev/null)"
	KERNEL="$(uname -r 2>/dev/null)"
	RELEASE="$(. /etc/openwrt_release 2>/dev/null; echo "${DISTRIB_RELEASE:-unknown}")"
	TARGET="$(. /etc/openwrt_release 2>/dev/null; echo "${DISTRIB_TARGET:-unknown}")"
	BOARD="$(sb_read /tmp/sysinfo/model)"
	[ -n "$BOARD" ] || BOARD="unknown"
	CPU_MODEL="$(awk -F: '/model name|Hardware|Processor/ {sub(/^[ \t]+/,"",$2); print $2; exit}' /proc/cpuinfo 2>/dev/null)"
	if [ -z "$CPU_MODEL" ] && [ -r /proc/device-tree/model ]; then
		CPU_MODEL="$(tr -d '\000' < /proc/device-tree/model 2>/dev/null)"
	fi
	CPU_COUNT="$(grep -c '^processor' /proc/cpuinfo 2>/dev/null)"
	[ -n "$CPU_COUNT" ] && [ "$CPU_COUNT" -gt 0 ] 2>/dev/null || CPU_COUNT=1
	MEM_TOTAL="$(awk '/MemTotal:/ {print $2; exit}' /proc/meminfo 2>/dev/null)"
	[ -n "$MEM_TOTAL" ] || MEM_TOTAL=0
	VIRT="physical-or-unknown"
	if grep -qiE 'lxc|container' /proc/1/cgroup 2>/dev/null || [ -e /.dockerenv ]; then
		VIRT="container"
	elif grep -qiE 'QEMU|KVM|VMware|VirtualBox|Hyper-V|Xen' /proc/cpuinfo 2>/dev/null; then
		VIRT="virtual-machine"
	elif [ -r /sys/hypervisor/type ]; then
		VIRT="virtual-machine"
	fi
	DMI_VENDOR="$(sb_read /sys/class/dmi/id/sys_vendor)"
	DMI_PRODUCT="$(sb_read /sys/class/dmi/id/product_name)"
	NET_IFACES="$(ls /sys/class/net 2>/dev/null | tr '\n' ' ')"
	NET_DRIVERS=""
	for iface in $NET_IFACES; do
		driver="$(readlink "/sys/class/net/$iface/device/driver" 2>/dev/null)"
		[ -n "$driver" ] || driver="unknown"
		driver="${driver##*/}"
		NET_DRIVERS="$NET_DRIVERS $iface:$driver"
	done
	[ -r /proc/sys/net/ipv4/tcp_congestion_control ] && TCP_CC="$(cat /proc/sys/net/ipv4/tcp_congestion_control)" || TCP_CC="unavailable"
	[ -r /proc/sys/net/ipv4/tcp_available_congestion_control ] && TCP_CC_AVAILABLE="$(cat /proc/sys/net/ipv4/tcp_available_congestion_control)" || TCP_CC_AVAILABLE="unknown"
	export ARCH KERNEL RELEASE TARGET BOARD CPU_MODEL CPU_COUNT MEM_TOTAL VIRT DMI_VENDOR DMI_PRODUCT NET_IFACES NET_DRIVERS TCP_CC TCP_CC_AVAILABLE
}

sb_status() {
	echo "architecture=$ARCH"
	echo "kernel=$KERNEL"
	echo "release=$RELEASE"
	echo "target=$TARGET"
	echo "board=$BOARD"
	echo "cpu_model=$CPU_MODEL"
	echo "cpu_count=$CPU_COUNT"
	echo "mem_total_kb=$MEM_TOTAL"
	echo "environment=$VIRT"
	echo "dmi_vendor=$DMI_VENDOR"
	echo "dmi_product=$DMI_PRODUCT"
	echo "network_interfaces=$NET_IFACES"
	echo "network_drivers=$NET_DRIVERS"
	echo "tcp_congestion_control=$TCP_CC"
	echo "available_congestion_control=$TCP_CC_AVAILABLE"
}
