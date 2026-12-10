#!/bin/sh

sb_read() {
	[ -r "$1" ] && head -n 1 "$1" 2>/dev/null
}

sb_detect() {
	ARCH="$(uname -m 2>/dev/null)"
	KERNEL="$(uname -r 2>/dev/null)"
	OPENWRT_RELEASE=""
	OPENWRT_TARGET=""
	OPENWRT_REVISION=""
	if [ -r /etc/openwrt_release ]; then
		. /etc/openwrt_release 2>/dev/null
		OPENWRT_RELEASE="${DISTRIB_RELEASE:-}"
		OPENWRT_TARGET="${DISTRIB_TARGET:-}"
		OPENWRT_REVISION="${DISTRIB_REVISION:-}"
	fi
	OS_ID="unknown"
	OS_NAME="未知系统"
	OS_VERSION="未知"
	if [ -r /etc/os-release ]; then
		OS_ID="$(awk -F= '$1=="ID" {gsub(/"/,"",$2); print $2; exit}' /etc/os-release)"
		OS_NAME="$(awk -F= '$1=="PRETTY_NAME" {sub(/^[^=]*=/,""); gsub(/^"|"$ /,""); gsub(/^"|"$/,""); print; exit}' /etc/os-release)"
		OS_VERSION="$(awk -F= '$1=="VERSION_ID" {gsub(/"/,"",$2); print $2; exit}' /etc/os-release)"
	fi
	[ -n "$OS_ID" ] || OS_ID="unknown"
	[ -n "$OS_NAME" ] || OS_NAME="未知系统"
	[ -n "$OS_VERSION" ] || OS_VERSION="未知"
	RELEASE="${OPENWRT_RELEASE:-$OS_VERSION}"
	[ -n "$RELEASE" ] || RELEASE="未知"
	TARGET="${OPENWRT_TARGET:-未知}"
	BOARD="$(sb_read /tmp/sysinfo/model)"
	[ -n "$BOARD" ] || BOARD="$(sb_read /sys/firmware/devicetree/base/model)"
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

	case "$ARCH" in
		x86_64|amd64) ARCH_FAMILY="x86_64" ;;
		aarch64|arm64) ARCH_FAMILY="ARM64" ;;
		arm*|armv*) ARCH_FAMILY="ARM 32位" ;;
		mips*|mipsel*) ARCH_FAMILY="MIPS" ;;
		riscv64) ARCH_FAMILY="RISC-V 64位" ;;
		*) ARCH_FAMILY="其他/未知" ;;
	esac

	INIT_SYSTEM="未知"
	if [ -x /sbin/procd ] || [ -x /sbin/init ] && grep -q procd /proc/1/comm 2>/dev/null; then
		INIT_SYSTEM="procd"
	elif [ -d /run/systemd/system ]; then
		INIT_SYSTEM="systemd"
	elif [ -x /sbin/init ]; then
		INIT_SYSTEM="SysV/其他 init"
	fi

	VIRT="物理机或未知环境"
	CONTAINER="否/未检测到"
	VIRT_VENDOR="未知"
	# Container checks take precedence: containers share the host kernel.
	if grep -qiE 'lxc|docker|containerd|kubepods|podman' /proc/1/cgroup /proc/self/mountinfo 2>/dev/null || [ -e /.dockerenv ] || [ -e /run/.containerenv ]; then
		VIRT="容器环境"
		CONTAINER="是"
		if grep -qi lxc /proc/1/cgroup /proc/self/mountinfo 2>/dev/null; then
			VIRT_VENDOR="LXC"
		elif grep -qiE 'docker|containerd' /proc/1/cgroup /proc/self/mountinfo 2>/dev/null || [ -e /.dockerenv ]; then
			VIRT_VENDOR="Docker/containerd"
		elif grep -qi podman /proc/1/cgroup /proc/self/mountinfo 2>/dev/null || [ -e /run/.containerenv ]; then
			VIRT_VENDOR="Podman"
		else
			VIRT_VENDOR="其他容器"
		fi
	else
		if command -v systemd-detect-virt >/dev/null 2>&1; then
			detected_virt="$(systemd-detect-virt 2>/dev/null)"
			case "$detected_virt" in
				none|"") ;;
				lxc|docker|podman|container) VIRT="容器环境"; CONTAINER="是"; VIRT_VENDOR="$detected_virt" ;;
				*) VIRT="虚拟机环境"; VIRT_VENDOR="$detected_virt" ;;
			esac
		fi
		if [ "$VIRT" = "物理机或未知环境" ]; then
			if grep -qiE 'QEMU|KVM|VMware|VirtualBox|Hyper-V|Xen|Bochs|Parallels|BHYVE' /proc/cpuinfo /sys/class/dmi/id/sys_vendor /sys/class/dmi/id/product_name 2>/dev/null || [ -r /sys/hypervisor/type ]; then
				VIRT="虚拟机环境"
				if grep -qiE 'QEMU|KVM' /proc/cpuinfo /sys/class/dmi/id/sys_vendor /sys/class/dmi/id/product_name 2>/dev/null; then VIRT_VENDOR="KVM/QEMU"; fi
				if grep -qi VMware /sys/class/dmi/id/sys_vendor /sys/class/dmi/id/product_name 2>/dev/null; then VIRT_VENDOR="VMware"; fi
				if grep -qi VirtualBox /sys/class/dmi/id/sys_vendor /sys/class/dmi/id/product_name 2>/dev/null; then VIRT_VENDOR="VirtualBox"; fi
				if grep -qi Hyper-V /sys/class/dmi/id/sys_vendor /sys/class/dmi/id/product_name 2>/dev/null; then VIRT_VENDOR="Hyper-V"; fi
				if grep -qi Xen /sys/class/dmi/id/sys_vendor /sys/class/dmi/id/product_name 2>/dev/null; then VIRT_VENDOR="Xen"; fi
			fi
		fi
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
		[ -n "$driver" ] || driver="虚拟/内核内置或未知"
		driver="${driver##*/}"
		NET_DRIVERS="$NET_DRIVERS $iface:$driver"
	done
	DEFAULT_ROUTE="$(ip route show default 2>/dev/null | head -n 1)"
	DEFAULT_DEV="$(printf '%s\n' "$DEFAULT_ROUTE" | awk '{for(i=1;i<=NF;i++) if($i=="dev") {print $(i+1); exit}}')"
	WAN_DEV=""
	if command -v ubus >/dev/null 2>&1 && command -v jsonfilter >/dev/null 2>&1; then
		wan_status="$(ubus call network.interface.wan status 2>/dev/null)"
		WAN_DEV="$(printf '%s' "$wan_status" | jsonfilter -e '@.l3_device' 2>/dev/null)"
		[ -n "$WAN_DEV" ] || WAN_DEV="$(printf '%s' "$wan_status" | jsonfilter -e '@.device' 2>/dev/null)"
	fi
	if [ -n "$WAN_DEV" ] && [ -d "/sys/class/net/$WAN_DEV" ]; then
		ROUTER_ROLE="主路由候选（检测到 WAN 接口）"
	elif [ -n "$DEFAULT_DEV" ]; then
		ROUTER_ROLE="旁路由/普通网关候选（默认出口：$DEFAULT_DEV）"
	else
		ROUTER_ROLE="无法判断（未发现活动 WAN 或默认路由）"
	fi
	ROUTE_MODE="未知"
	[ -n "$DEFAULT_DEV" ] && ROUTE_MODE="默认路由出口：$DEFAULT_DEV"

	[ -r /proc/sys/net/ipv4/tcp_congestion_control ] && TCP_CC="$(cat /proc/sys/net/ipv4/tcp_congestion_control)" || TCP_CC="不可用"
	[ -r /proc/sys/net/ipv4/tcp_available_congestion_control ] && TCP_CC_AVAILABLE="$(cat /proc/sys/net/ipv4/tcp_available_congestion_control)" || TCP_CC_AVAILABLE="未知"
	ETHTOOL_AVAILABLE="否"; command -v ethtool >/dev/null 2>&1 && ETHTOOL_AVAILABLE="是"
	TC_AVAILABLE="否"; command -v tc >/dev/null 2>&1 && TC_AVAILABLE="是"
	SYSCTL_TUNING_AVAILABLE="否"
	SYSCTL_TUNING_REASON="目标内核参数不可写或未检测"
	if [ "$CONTAINER" = "是" ]; then
		SYSCTL_TUNING_REASON="检测到容器环境，共享宿主机内核，默认禁止自动修改内核参数"
	elif [ -r /proc/sys/net/core/netdev_max_backlog ] && [ -w /proc/sys/net/core/netdev_max_backlog ] &&
		[ -r /proc/sys/net/core/somaxconn ] && [ -w /proc/sys/net/core/somaxconn ] &&
		[ -r /proc/sys/net/ipv4/tcp_max_syn_backlog ] && [ -w /proc/sys/net/ipv4/tcp_max_syn_backlog ]; then
		SYSCTL_TUNING_AVAILABLE="是"
		SYSCTL_TUNING_REASON="目标参数存在且当前进程具备写权限"
	else
		SYSCTL_TUNING_REASON="一个或多个目标参数不存在或当前进程无写权限"
	fi
	export ARCH ARCH_FAMILY KERNEL RELEASE TARGET OPENWRT_RELEASE OPENWRT_REVISION OS_ID OS_NAME OS_VERSION INIT_SYSTEM BOARD CPU_MODEL CPU_COUNT MEM_TOTAL MEM_TOTAL_MB VIRT CONTAINER VIRT_VENDOR DMI_VENDOR DMI_PRODUCT NET_IFACES NET_DRIVERS TCP_CC TCP_CC_AVAILABLE WAN_DEV DEFAULT_DEV DEFAULT_ROUTE ROUTER_ROLE ROUTE_MODE ETHTOOL_AVAILABLE TC_AVAILABLE SYSCTL_TUNING_AVAILABLE SYSCTL_TUNING_REASON
}

sb_status() {
	printf '系统类型：%s\n' "$OS_NAME"
	printf '系统 ID/版本：%s / %s\n' "$OS_ID" "$OS_VERSION"
	printf 'OpenWrt 版本：%s\n' "$RELEASE"
	printf 'OpenWrt 固件目标：%s\n' "$TARGET"
	printf 'OpenWrt 修订版本：%s\n' "${OPENWRT_REVISION:-未知}"
	printf '系统架构：%s（%s）\n' "$ARCH" "$ARCH_FAMILY"
	printf '内核版本：%s\n' "$KERNEL"
	printf '初始化系统：%s\n' "$INIT_SYSTEM"
	printf '设备型号：%s\n' "$BOARD"
	printf '处理器型号：%s\n' "$CPU_MODEL"
	printf '处理器核心数：%s\n' "$CPU_COUNT"
	printf '物理内存：%s MB\n' "$MEM_TOTAL_MB"
	printf '运行环境：%s\n' "$VIRT"
	printf '容器环境：%s\n' "$CONTAINER"
	printf '虚拟化/容器类型：%s\n' "$VIRT_VENDOR"
	printf 'DMI 制造商：%s\n' "$DMI_VENDOR"
	printf 'DMI 产品型号：%s\n' "$DMI_PRODUCT"
	printf '网络接口：%s\n' "$NET_IFACES"
	printf '网卡驱动：%s\n' "${NET_DRIVERS# }"
	printf '路由角色判断：%s\n' "$ROUTER_ROLE"
	printf '默认路由：%s\n' "${DEFAULT_ROUTE:-未检测到}"
	printf 'WAN 设备：%s\n' "${WAN_DEV:-未检测到}"
	printf 'ethtool 支持：%s；tc 支持：%s\n' "$ETHTOOL_AVAILABLE" "$TC_AVAILABLE"
	printf '内核参数调优权限：%s\n' "${SYSCTL_TUNING_AVAILABLE:-未知}"
	printf '调优权限说明：%s\n' "${SYSCTL_TUNING_REASON:-未知}"
	printf '当前 TCP 拥塞控制：%s\n' "$TCP_CC"
	printf '内核可用拥塞控制算法：%s\n' "$TCP_CC_AVAILABLE"
}
