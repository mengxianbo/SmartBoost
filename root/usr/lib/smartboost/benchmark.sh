#!/bin/sh
# Controlled router-originated throughput A/B test. Requires a reachable iperf3 server.
SB_STATE=${SB_STATE:-/var/run/smartboost}
SB_PROC_FS=${SB_PROC_FS:-/proc}
SB_SYS_ROOT=${SB_SYS_ROOT:-/sys}

sb_rate() {
	json="$1"
	field="$2"
	value="$(printf '%s' "$json" | jsonfilter -e "$field" 2>/dev/null | head -n 1)"
	case "$value" in ''|*[!0-9.]*) echo 0 ;; *) awk -v n="$value" 'BEGIN {printf "%.0f", n}' ;; esac
}

sb_snapshot() {
	out="$1"
	{
		echo '[cpu]'
		grep '^cpu[0-9]' "$SB_PROC_FS/stat" 2>/dev/null || true
		echo '[softnet]'
		cat "$SB_PROC_FS/net/softnet_stat" 2>/dev/null || true
		echo '[iface]'
		for iface in "$SB_SYS_ROOT"/class/net/*; do
			[ -d "$iface/statistics" ] || continue
			for counter in rx_packets tx_packets rx_dropped tx_dropped rx_errors tx_errors; do
				f="$iface/statistics/$counter"
				[ -r "$f" ] || continue
				printf '%s %s\n' "$f" "$(cat "$f" 2>/dev/null)"
			done
		done
	} > "$out"
}

sb_report_delta() {
	before="$1"
	after="$2"
	echo "=== 负载期间资源计数增量 ==="
	awk '
	function hx(s, i, n, c) {
		n=0
		for(i=1;i<=length(s);i++) {
			c=index("0123456789abcdef",tolower(substr(s,i,1)))-1
			if(c<0) return 0
			n=n*16+c
		}
		return n
	}
	FNR==1 {file++}
	/^\[cpu\]$/ {section="cpu"; next}
	/^\[softnet\]$/ {section="softnet"; next}
	/^\[iface\]$/ {section="iface"; next}
	section=="cpu" && /^cpu[0-9]/ {
		id=$1; cpus[id]=1; total=0; for(i=2;i<=NF;i++) total+=$i
		idle=$5+$6; ct[file,id]=total; ci[file,id]=idle; next
	}
	section=="softnet" {
		drop[file]+=hx($2); squeeze[file]+=hx($3); next
	}
	section=="iface" {net[file,$1]=$2; netkeys[$1]=1; next}
	END {
		for(cpu in cpus) {
			if(((1 SUBSEP cpu) in ct) && ((2 SUBSEP cpu) in ct)) {
				dt=ct[2,cpu]-ct[1,cpu]; di=ci[2,cpu]-ci[1,cpu]
				if(dt>0) {busy=100*(dt-di)/dt; printf "CPU %s 忙碌率：%.1f%%\n",cpu,busy; if(busy>=90) printf "瓶颈提示：CPU %s 在测试窗口接近满载。\n",cpu}
			}
		}
		printf "softnet dropped 增量：%.0f；time_squeeze 增量：%.0f\n",drop[2]-drop[1],squeeze[2]-squeeze[1]
		for(k in netkeys) if(((1 SUBSEP k) in net) && ((2 SUBSEP k) in net)) printf "%s 增量：%.0f\n",k,net[2,k]-net[1,k]
	}' "$before" "$after"
}

sb_iperf_bidir() {
	iperf3 -c "$1" --bidir -t "$2" -J
}

sb_iperf() {
	mode="$1"
	server="$2"
	duration="$3"
	if [ "$mode" = "download" ]; then
		iperf3 -c "$server" -t "$duration" -J -R
	else
		iperf3 -c "$server" -t "$duration" -J
	fi
}

sb_benchmark() {
	server="$1"
	duration="${2:-10}"
	case "$server" in ''|*[!A-Za-z0-9._:-]*) echo "服务器地址格式无效。"; return 2 ;; esac
	case "$duration" in ''|*[!0-9]*) echo "测试时长必须是秒数。"; return 2 ;; esac
	[ "$duration" -ge 5 ] && [ "$duration" -le 30 ] || { echo "测试时长范围为 5-30 秒。"; return 2; }
	command -v iperf3 >/dev/null 2>&1 || { echo "缺少 iperf3，请先安装 iperf3，并在对端启动 iperf3 -s。"; return 2; }
	command -v jsonfilter >/dev/null 2>&1 || { echo "缺少 jsonfilter，无法安全解析 iperf3 JSON。"; return 2; }
	[ "$CONTAINER" != "是" ] || { echo "容器环境默认禁止自动内核调优；本次只允许手动性能检测。"; return 2; }
	mkdir -p "$SB_STATE"
	[ ! -s "$SB_STATE/sysctl.changed" ] || { echo "检测到已有 SmartBoost 调优记录。请先执行 smartboost rollback，再运行基准测试，避免误回滚已有设置。"; return 2; }
	echo "测试模式：路由器自身到远端 iperf3 服务端；不是两台有线客户端的纯转发测试。"
	echo "服务器：$server；单方向时长：${duration}s；测试会实际占用带宽。"
	echo "请确保服务端由你控制、链路空闲，并确认套餐/网络允许该流量。"
	before="$SB_STATE/benchmark.before"
	after="$SB_STATE/benchmark.after"
	echo "=== 优化前：上传基线 ==="
	up_json="$(sb_iperf upload "$server" "$duration")" || { echo "上传基线失败，未应用优化。"; return 1; }
	up_before="$(sb_rate "$up_json" '@.end.sum_sent.bits_per_second')"
	echo "=== 优化前：下载基线 ==="
	down_json="$(sb_iperf download "$server" "$duration")" || { echo "下载基线失败，未应用优化。"; return 1; }
	down_before="$(sb_rate "$down_json" '@.end.sum_received.bits_per_second')"
	echo "=== 优化前：双向并发基线（iperf3 --bidir）==="
	bidir_json="$(sb_iperf_bidir "$server" "$duration")" || { echo "需要支持 --bidir 的 iperf3 3.7+，双向基线失败，未应用优化。"; return 1; }
	bidir_up_before="$(sb_rate "$bidir_json" '@.end.sum_sent.bits_per_second')"
	bidir_down_before="$(sb_rate "$bidir_json" '@.end.sum_received.bits_per_second')"
	[ "$up_before" -gt 0 ] && [ "$down_before" -gt 0 ] && [ "$bidir_up_before" -gt 0 ] && [ "$bidir_down_before" -gt 0 ] || { echo "基线结果无效，未应用优化。"; return 1; }
	sb_snapshot "$before"
	echo "基线上传：$((up_before / 1000000)) Mbps；基线下载：$((down_before / 1000000)) Mbps"
	echo "=== 应用 SmartBoost 候选优化 ==="
	sb_apply || { echo "优化应用失败。"; return 1; }
	echo "=== 优化后：上传复测 ==="
	up_json="$(sb_iperf upload "$server" "$duration")" || { echo "上传复测失败，执行回滚。"; sb_rollback; return 1; }
	up_after="$(sb_rate "$up_json" '@.end.sum_sent.bits_per_second')"
	echo "=== 优化后：下载复测 ==="
	down_json="$(sb_iperf download "$server" "$duration")" || { echo "下载复测失败，执行回滚。"; sb_rollback; return 1; }
	down_after="$(sb_rate "$down_json" '@.end.sum_received.bits_per_second')"
	echo "=== 优化后：双向并发复测 ==="
	bidir_json="$(sb_iperf_bidir "$server" "$duration")" || { echo "双向复测失败，执行回滚。"; sb_rollback; return 1; }
	bidir_up_after="$(sb_rate "$bidir_json" '@.end.sum_sent.bits_per_second')"
	bidir_down_after="$(sb_rate "$bidir_json" '@.end.sum_received.bits_per_second')"
	sb_snapshot "$after"
	sb_report_delta "$before" "$after"
	echo "=== A/B 结果 ==="
	echo "上传：$((up_before / 1000000)) -> $((up_after / 1000000)) Mbps"
	echo "下载：$((down_before / 1000000)) -> $((down_after / 1000000)) Mbps"
	echo "双向上传：$((bidir_up_before / 1000000)) -> $((bidir_up_after / 1000000)) Mbps"
	echo "双向下载：$((bidir_down_before / 1000000)) -> $((bidir_down_after / 1000000)) Mbps"
	# Require >=2% gain in both directions to keep changes; otherwise restore.
	if [ "$up_after" -ge $((up_before * 102 / 100)) ] && [ "$down_after" -ge $((down_before * 102 / 100)) ] && [ "$bidir_up_after" -ge $((bidir_up_before * 102 / 100)) ] && [ "$bidir_down_after" -ge $((bidir_down_before * 102 / 100)) ]; then
		echo "结果：上传和下载均达到至少 2% 的提升门槛，保留本次优化。"
		echo "$up_before $up_after $down_before $down_after $bidir_up_before $bidir_up_after $bidir_down_before $bidir_down_after" > "$SB_STATE/benchmark.result"
	else
		echo "结果：未能证明上传和下载均提升至少 2%，自动回滚本次参数。"
		sb_rollback
		echo "$up_before $up_after $down_before $down_after $bidir_up_before $bidir_up_after $bidir_down_before $bidir_down_after" > "$SB_STATE/benchmark.result"
	fi
	echo "注意：单轮 A/B 会受公网波动影响；正式判断请在相同有线链路、相近时段重复多轮。"
	echo "本模式测量路由器本机网络栈；要测真正 LAN-WAN 转发，需在 LAN 与 WAN 两侧各放置有线 iperf3 端点。"
}
