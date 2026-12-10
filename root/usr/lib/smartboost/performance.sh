#!/bin/sh

# Read-only WAN and forwarding bottleneck diagnostics. Never changes network state.
sb_performance() {
	SB_SYS_ROOT="${SB_SYS_ROOT:-/sys}"
	SB_PROC_ROOT="${SB_PROC_ROOT:-/proc}"
	wan_if=""
	if [ -r /lib/functions/network.sh ]; then
		. /lib/functions/network.sh
		network_flush_cache 2>/dev/null
		network_get_device wan_if wan 2>/dev/null || true
	fi
	if [ -z "$wan_if" ] && command -v ubus >/dev/null 2>&1 && command -v jsonfilter >/dev/null 2>&1; then
		wan_status="$(ubus call network.interface.wan status 2>/dev/null)"
		wan_if="$(printf '%s' "$wan_status" | jsonfilter -e '@.l3_device' 2>/dev/null)"
		[ -n "$wan_if" ] || wan_if="$(printf '%s' "$wan_status" | jsonfilter -e '@.device' 2>/dev/null)"
	fi
	# Bypass routers may not define a logical WAN interface.
	if [ -z "$wan_if" ]; then
		default_route="$(ip route show default 2>/dev/null | head -n 1)"
		wan_if="$(printf '%s\n' "$default_route" | awk '{for (i=1; i<=NF; i++) if ($i=="dev") {print $(i+1); exit}}')"
	fi

	echo "=== 宽带与转发性能检测（只读）==="
	case "$wan_if" in *[!A-Za-z0-9_.:-]*|'') wan_if="" ;; esac
	if [ -z "$wan_if" ] || [ ! -d "$SB_SYS_ROOT/class/net/$wan_if" ]; then
		echo "WAN/默认出口设备：未能自动识别，请检查路由配置"
	else
		iface_root="$SB_SYS_ROOT/class/net/$wan_if"
		echo "WAN/默认出口接口：$wan_if"
		for item in operstate carrier mtu tx_queue_len speed duplex; do
			file="$iface_root/$item"
			[ -r "$file" ] && printf '%s：%s\n' "$item" "$(cat "$file" 2>/dev/null)"
		done
		driver="未知"
		[ -L "$iface_root/device/driver" ] && driver="$(readlink "$iface_root/device/driver" 2>/dev/null)"
		[ -n "$driver" ] && driver="${driver##*/}"
		printf '网卡驱动：%s\n' "$driver"
		bus="未知"
		[ -L "$iface_root/device" ] && bus="$(readlink "$iface_root/device" 2>/dev/null)"
		[ -n "$bus" ] && printf '网卡设备路径：%s\n' "$bus"
		if command -v ethtool >/dev/null 2>&1; then
			echo "网卡协商信息："
			ethtool "$wan_if" 2>/dev/null | awk -F': ' '/Speed:|Duplex:|Auto-negotiation:|Link detected:/ {print $1 "：" $2}'
			ethtool -i "$wan_if" 2>/dev/null | awk -F': ' '/driver:|version:|firmware-version:|bus-info:/ {print "网卡 " $1 "：" $2}'
		else
			echo "ethtool：未安装，跳过协商与驱动详情"
		fi
		for counter in rx_errors tx_errors rx_dropped tx_dropped; do
			file="$iface_root/statistics/$counter"
			[ -r "$file" ] && printf '%s：%s\n' "$counter" "$(cat "$file" 2>/dev/null)"
		done
		echo "网卡中断（若驱动提供独立 IRQ）："
		if [ -r "$SB_PROC_ROOT/interrupts" ]; then
			irq_lines="$(grep -i "$wan_if" "$SB_PROC_ROOT/interrupts" 2>/dev/null | head -n 8)"
			[ -n "$irq_lines" ] && printf '%s\n' "$irq_lines" || echo "未找到包含接口名的独立中断行（可能使用共享 IRQ/NAPI）"
		else
			echo "当前环境不提供 /proc/interrupts"
		fi
	fi

	echo "=== CPU 与网络软中断 ==="
	for f in "$SB_SYS_ROOT"/devices/system/cpu/cpu[0-9]*/cpufreq/scaling_cur_freq; do
		[ -r "$f" ] || continue
		printf '%s：%s kHz\n' "${f%/cpufreq/*}" "$(cat "$f" 2>/dev/null)"
	done
	if [ -r "$SB_PROC_ROOT/softirqs" ]; then
		awk '/NET_RX:|NET_TX:/ {print}' "$SB_PROC_ROOT/softirqs"
	fi
	if [ -r "$SB_PROC_ROOT/net/softnet_stat" ]; then
		awk '
		function hexval(s, i, n, c) {
			n=0
			for (i=1; i<=length(s); i++) {
				c=index("0123456789abcdef", tolower(substr(s,i,1)))-1
				if (c<0) return 0
				n=n*16+c
			}
			return n
		}
		{drop+=hexval($2); squeeze+=hexval($3)}
		END {printf "softnet 累计 dropped：%.0f，time_squeeze：%.0f\n", drop, squeeze}
		' "$SB_PROC_ROOT/net/softnet_stat" 2>/dev/null
	fi

	echo "=== 初步瓶颈提示 ==="
	if [ -n "$wan_if" ] && [ -r "$SB_SYS_ROOT/class/net/$wan_if/operstate" ]; then
		state="$(cat "$SB_SYS_ROOT/class/net/$wan_if/operstate" 2>/dev/null)"
		[ "$state" = "up" ] || echo "提示：出口链路当前不是 up；先检查网线、交换机端口或虚拟网卡连接。"
		speed="$(cat "$SB_SYS_ROOT/class/net/$wan_if/speed" 2>/dev/null)"
		case "$speed" in
			*[!0-9]*|' '|''|-1) echo "提示：未取得有效协商速率，不能据此判断链路上限。" ;;
			*) [ "$speed" -ge 1000 ] 2>/dev/null || echo "提示：网口报告的链路速率低于 1Gbps；需核对网卡、线缆、交换机端口及两端协商设置。" ;;
		esac
	fi
	echo "提示：累计错误/丢弃计数不代表当前仍在丢包；请比较两次采样增量。"
	echo "提示：softnet dropped/time_squeeze 累计计数；持续增长才支持 CPU/软中断处理压力判断。"
	echo "提示：网卡链路速率不等于运营商套餐速率；CPU 频率和中断计数也不能单独证明转发瓶颈。"
	echo "本检测不会主动产生测速流量，也不会修改 WAN、路由、防火墙、卸载或 CPU 调频设置。"
}
