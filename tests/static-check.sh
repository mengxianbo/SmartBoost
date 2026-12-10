#!/bin/sh
set -eu

ROOT="$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)"
for file in \
	"$ROOT/root/usr/sbin/smartboost" \
	"$ROOT/root/usr/lib/smartboost/detect.sh" \
	"$ROOT/root/usr/lib/smartboost/performance.sh" \
	"$ROOT/root/usr/lib/smartboost/benchmark.sh" \
	"$ROOT/root/usr/lib/smartboost/optimizer.sh" \
	"$ROOT/root/usr/lib/smartboost/rollback.sh" \
	"$ROOT/root/etc/init.d/smartboost" \
	"$ROOT/root/etc/uci-defaults/90-smartboost"; do
	sh -n "$file"
done

if command -v luac >/dev/null 2>&1; then
	luac -p "$ROOT/luasrc/controller/smartboost.lua"
fi

# Guard the LuCI action against missing CSRF validation and unsafe HTML output.
grep -Fq 'dispatcher.test_post_security()' "$ROOT/luasrc/controller/smartboost.lua"
grep -Fq 'luci.util.pcdata' "$ROOT/luasrc/view/smartboost/status.htm"
grep -Fq "textContent =" "$ROOT/luasrc/view/smartboost/status.htm"
grep -Fq "xhr.responseText" "$ROOT/luasrc/view/smartboost/status.htm"
grep -Fq '系统架构：' "$ROOT/root/usr/lib/smartboost/detect.sh"
grep -Fq '路由角色判断：' "$ROOT/root/usr/lib/smartboost/detect.sh"
grep -Fq '虚拟化/容器类型：' "$ROOT/root/usr/lib/smartboost/detect.sh"
grep -Fq '旁路由/普通网关候选' "$ROOT/root/usr/lib/smartboost/detect.sh"
grep -Fq '共享宿主机内核' "$ROOT/root/usr/lib/smartboost/optimizer.sh"
grep -Fq '内核参数调优权限：' "$ROOT/root/usr/lib/smartboost/detect.sh"
grep -Fq '优化状态：已应用' "$ROOT/root/usr/sbin/smartboost"
grep -Fq 'performance)' "$ROOT/root/usr/sbin/smartboost"
grep -Fq 'benchmark)' "$ROOT/root/usr/sbin/smartboost"
grep -Fq 'iperf3' "$ROOT/root/usr/lib/smartboost/benchmark.sh"
grep -Fq '自动回滚本次参数' "$ROOT/root/usr/lib/smartboost/benchmark.sh"
grep -Fq '宽带瓶颈检测' "$ROOT/luasrc/view/smartboost/status.htm"
grep -Fq '本检测不会主动产生测速流量' "$ROOT/root/usr/lib/smartboost/performance.sh"
grep -Fq '网卡驱动：' "$ROOT/root/usr/lib/smartboost/performance.sh"
grep -Fq '网卡中断' "$ROOT/root/usr/lib/smartboost/performance.sh"
grep -Fq 'softnet dropped/time_squeeze' "$ROOT/root/usr/lib/smartboost/performance.sh"
grep -Fq '累计错误/丢弃计数不代表当前仍在丢包' "$ROOT/root/usr/lib/smartboost/performance.sh"
sh -n "$ROOT/root/usr/lib/smartboost/performance.sh"

# Verify that environment detection now emits Chinese labels.
. "$ROOT/root/usr/lib/smartboost/detect.sh"
ARCH="x86_64"
ARCH_FAMILY="x86_64"
OS_NAME="测试 OpenWrt"
OS_ID="openwrt"
OS_VERSION="24.10.8"
INIT_SYSTEM="procd"
OPENWRT_REVISION="测试修订"
CONTAINER="否/未检测到"
VIRT_VENDOR="KVM/QEMU"
ROUTER_ROLE="主路由候选"
DEFAULT_ROUTE="default via 192.0.2.1 dev eth0"
WAN_DEV="eth0"
ETHTOOL_AVAILABLE="否"
TC_AVAILABLE="否"
KERNEL="6.6.1"
RELEASE="24.10.8"
TARGET="x86/64"
BOARD="测试设备"
CPU_MODEL="测试 CPU"
CPU_COUNT=4
MEM_TOTAL=1048576
MEM_TOTAL_MB=1024
VIRT="虚拟机环境"
DMI_VENDOR="测试厂商"
DMI_PRODUCT="测试型号"
NET_IFACES="eth0"
NET_DRIVERS="eth0:virtio_net"
TCP_CC="cubic"
TCP_CC_AVAILABLE="reno cubic"
status_output="$(sb_status)"
printf '%s\n' "$status_output" | grep -Fq '系统架构：x86_64'
printf '%s\n' "$status_output" | grep -Fq '运行环境：虚拟机环境'
printf '%s\n' "$status_output" | grep -Fq '物理内存：1024 MB'

# Exercise optimizer and rollback against a temporary fake procfs tree.
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT HUP INT TERM
export SB_STATE="$TMP/state"
export SB_PROC_ROOT="$TMP/proc"
mkdir -p "$SB_PROC_ROOT/net/core" "$SB_PROC_ROOT/net/ipv4"
printf '100\n' > "$SB_PROC_ROOT/net/core/netdev_max_backlog"
printf '128\n' > "$SB_PROC_ROOT/net/core/somaxconn"
printf '256\n' > "$SB_PROC_ROOT/net/ipv4/tcp_max_syn_backlog"
MEM_TOTAL=1048576
CONTAINER="否/未检测到"
SYSCTL_TUNING_AVAILABLE="是"
SYSCTL_TUNING_REASON="测试环境允许"
. "$ROOT/root/usr/lib/smartboost/optimizer.sh"
. "$ROOT/root/usr/lib/smartboost/rollback.sh"
sb_apply >/dev/null
[ "$(cat "$SB_PROC_ROOT/net/core/netdev_max_backlog")" = "4096" ]
[ "$(cat "$SB_PROC_ROOT/net/core/somaxconn")" = "1024" ]
[ "$(cat "$SB_PROC_ROOT/net/ipv4/tcp_max_syn_backlog")" = "2048" ]
[ "$(wc -l < "$SB_STATE/sysctl.changed" | tr -d ' ')" = "3" ]

# A later administrator change must survive rollback.
printf '777\n' > "$SB_PROC_ROOT/net/core/somaxconn"
sb_rollback >/dev/null
[ "$(cat "$SB_PROC_ROOT/net/core/netdev_max_backlog")" = "100" ]
[ "$(cat "$SB_PROC_ROOT/net/core/somaxconn")" = "777" ]
[ "$(cat "$SB_PROC_ROOT/net/ipv4/tcp_max_syn_backlog")" = "256" ]
# A skipped entry must remain available for a later safe retry.
[ -s "$SB_STATE/sysctl.changed" ]
[ "$(wc -l < "$SB_STATE/sysctl.changed" | tr -d ' ')" = "1" ]
[ -s "$SB_STATE/sysctl.before" ]
# If the current value later matches SmartBoost's applied value, retry restores it.
printf '1024\n' > "$SB_PROC_ROOT/net/core/somaxconn"
sb_rollback >/dev/null
[ "$(cat "$SB_PROC_ROOT/net/core/somaxconn")" = "128" ]
[ ! -e "$SB_STATE/sysctl.changed" ]
[ ! -e "$SB_STATE/sysctl.before" ]

# Containers share the host kernel: tuning must be skipped even if procfs appears writable.
rm -rf "$SB_STATE"
printf '100\n' > "$SB_PROC_ROOT/net/core/netdev_max_backlog"
printf '128\n' > "$SB_PROC_ROOT/net/core/somaxconn"
printf '256\n' > "$SB_PROC_ROOT/net/ipv4/tcp_max_syn_backlog"
CONTAINER="是"
SYSCTL_TUNING_AVAILABLE="是"
sb_apply > "$TMP/container-output"
grep -Fq '共享宿主机内核' "$TMP/container-output"
[ "$(cat "$SB_PROC_ROOT/net/core/netdev_max_backlog")" = "100" ]
[ "$(cat "$SB_PROC_ROOT/net/core/somaxconn")" = "128" ]
[ "$(cat "$SB_PROC_ROOT/net/ipv4/tcp_max_syn_backlog")" = "256" ]

echo "SmartBoost static, Chinese output, container safety, and rollback tests passed."
