#!/bin/sh

# Read-only WAN and forwarding bottleneck diagnostics. Never changes network state.
sb_performance() {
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
	# Bypass routers may not define a logical network.interface.wan.
	# In that case inspect the device used by the active default route.
	if [ -z "$wan_if" ]; then
		default_route="$(ip route show default 2>/dev/null | head -n 1)"
		wan_if="$(printf '%s\\n' "$default_route" | awk '{for (i=1; i<=NF; i++) if ($i=="dev") {print $(i+1); exit}}')"
	fi

	echo "=== 宽带与转发性能检测（只读）==="
	case "$wan_if" in
		*[!A-Za-z0-9_.:-]*|'') wan_if="" ;;
	esac
	if [ -z "$wan_if" ] || [ ! -d "/sys/class/net/$wan_if" ]; then
		echo "WAN 接口：未能自动识别，请检查 network.interface.wan"
	else
		echo "WAN 接口：$wan_if"
		for item in operstate carrier mtu tx_queue_len speed duplex; do
			file="/sys/class/net/$wan_if/$item"
			[ -r "$file" ] && printf '%s：%s\n' "$item" "$(cat "$file" 2>/dev/null)"
		done
		if command -v ethtool >/dev/null 2>&1; then
			echo "网卡协商信息："
			ethtool "$wan_if" 2>/dev/null | awk -F': ' '/Speed:|Duplex:|Auto-negotiation:|Link detected:/ {print $1 "：" $2}'
		else
			echo "ethtool：未安装，跳过驱动协商详情"
		fi
		for counter in rx_errors tx_errors rx_dropped tx_dropped; do
			file="/sys/class/net/$wan_if/statistics/$counter"
			[ -r "$file" ] && printf '%s：%s\n' "$counter" "$(cat "$file" 2>/dev/null)"
		done
	fi

	echo "=== CPU 频率与软中断 ==="
	for f in /sys/devices/system/cpu/cpu[0-9]*/cpufreq/scaling_cur_freq; do
		[ -r "$f" ] || continue
		printf '%s：%s kHz\n' "${f%/cpufreq/*}" "$(cat "$f" 2>/dev/null)"
	done
	if [ -r /proc/softirqs ]; then
		awk '/NET_RX:|NET_TX:/ {print}' /proc/softirqs
	fi
	if [ -r /proc/net/softnet_stat ]; then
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
		' /proc/net/softnet_stat 2>/dev/null
	fi

	echo "=== 检测说明 ==="
	echo "本检测不会主动产生测速流量，也不会修改 WAN、路由、防火墙、卸载或 CPU 调频设置。"
	echo "链路协商速率代表网口链路能力，不等于运营商套餐速率或互联网实测速率。"
	echo "请在有线客户端空闲网络下进行多轮测速；结合 CPU、丢包计数和网口协商速率定位瓶颈。"
}
