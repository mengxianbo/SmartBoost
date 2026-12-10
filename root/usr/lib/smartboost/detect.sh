#!/bin/sh

sb_read() {
	[ -r "$1" ] && head -n 1 "$1" 2>/dev/null
}

sb_detect() {
	ARCH="$(uname -m 2>/dev/null)"
	KERNEL="$(uname -r 2>/dev/null)"
	RELEASE="$(. /etc/openwrt_release 2>/dev/null; echo "${DISTRIB_RELEASE:-unknown}")"
	BOARD="$(. /etc/board.json 2>/dev/null; echo "${model:-unknown}")"
	CPU_MODEL="$(awk -F: '/model name|Hardware|Processor/ {sub(/^[ \t]+/,"",$2); print $2; exit}' /proc/cpuinfo 2>/dev/null)"
	[ -n "$CPU_MODEL" ] || CPU_MODEL="$(sb_read /proc/device-tree/model | tr -d '\000')"
	CPU_COUNT="$(grep -c '^processor' /proc/cpuinfo 2>/dev/null)"
	[ -n "$CPU_COUNT" ] && [ "$CPU_COUNT" -gt 0 ] 2>/dev/null || CPU_COUNT=1
	MEM_TOTAL="$(awk '/MemTotal:/ {print $2; exit}' /proc/meminfo 2>/dev/null)"
	[ -n "$MEM_TOTAL" ] || MEM_TOTAL=0
	VIRT="unknown"
	if command -v systemd-detect-virt >/dev/null 2>&1; then
		VIRT="$(systemd-detect-virt 2>/dev/null || echo none)"
	fi
	if grep -qiE 'lxc|container' /proc/1/cgroup 2>/dev/null || [ -e /.dockerenv ]; then
		VIRT="container"
	elif grep -qiE 'QEMU|KVM|VMware|VirtualBox|Hyper-V|Xen' /proc/cpuinfo 2>/dev/null; then
		VIRT="virtual-machine"
	elif [ "$VIRT" = "unknown" ]; then
		VIRT="physical-or-unknown"
	fi
	[ -r /proc/sys/net/ipv4/tcp_congestion_control ] && TCP_CC="$(cat /proc/sys/net/ipv4/tcp_congestion_control)" || TCP_CC="unavailable"
	[ -r /proc/sys/net/ipv4/tcp_available_congestion_control ] && TCP_CC_AVAILABLE="$(cat /proc/sys/net/ipv4/tcp_available_congestion_control)" || TCP_CC_AVAILABLE="unknown"
	export ARCH KERNEL RELEASE BOARD CPU_MODEL CPU_COUNT MEM_TOTAL VIRT TCP_CC TCP_CC_AVAILABLE
}

sb_status() {
	echo "architecture=$ARCH"
	echo "kernel=$KERNEL"
	echo "release=$RELEASE"
	echo "board=$BOARD"
	echo "cpu_model=$CPU_MODEL"
	echo "cpu_count=$CPU_COUNT"
	echo "mem_total_kb=$MEM_TOTAL"
	echo "environment=$VIRT"
	echo "tcp_congestion_control=$TCP_CC"
	echo "available_congestion_control=$TCP_CC_AVAILABLE"
}
