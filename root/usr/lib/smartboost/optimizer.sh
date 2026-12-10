#!/bin/sh

SB_STATE=${SB_STATE:-/var/run/smartboost}
SB_PROC_ROOT=${SB_PROC_ROOT:-/proc/sys}
SB_BACKUP="$SB_STATE/sysctl.before"
SB_CHANGED="$SB_STATE/sysctl.changed"

sb_sysctl_raise() {
	key="$1"
	target="$2"
	path="$SB_PROC_ROOT/$(echo "$key" | tr '.' '/')"
	[ -r "$path" ] && [ -w "$path" ] || return 0
	grep -Fq "$key " "$SB_CHANGED" 2>/dev/null && return 0
	old="$(cat "$path" 2>/dev/null)" || return 0
	case "$old" in
		''|*[!0-9]*) return 0 ;;
	esac
	[ "$old" -lt "$target" ] 2>/dev/null || return 0
	if ! grep -Fq "$key " "$SB_BACKUP" 2>/dev/null; then
		printf '%s %s\n' "$key" "$old" >> "$SB_BACKUP"
	fi
	if printf '%s\n' "$target" > "$path" 2>/dev/null; then
		actual="$(cat "$path" 2>/dev/null)"
		case "$actual" in
			''|*[!0-9]*) return 0 ;;
		esac
		printf '%s %s %s\n' "$key" "$old" "$actual" >> "$SB_CHANGED"
		if [ "$actual" -ne "$target" ] 2>/dev/null; then
			echo "内核将 $key 设置为 $actual（目标值 $target），已记录实际值。"
		fi
	fi
}

sb_apply() {
	if [ "$CONTAINER" = "是" ]; then
		echo "SmartBoost：检测到容器环境，默认不修改共享宿主机内核参数。"
		echo "如需调优，请在宿主机上运行 SmartBoost 并完成独立验证。"
		return 0
	fi
	if [ "${SYSCTL_TUNING_AVAILABLE:-是}" != "是" ]; then
		echo "SmartBoost：当前环境未通过内核参数写入能力检查，跳过调优。"
		echo "原因：${SYSCTL_TUNING_REASON:-能力不可用}"
		return 0
	fi
	mkdir -p "$SB_STATE"
	: >> "$SB_BACKUP"
	: >> "$SB_CHANGED"

	if [ "$MEM_TOTAL" -lt 131072 ] 2>/dev/null; then
		netdev_target=1024
		somaxconn_target=256
		syn_target=512
	elif [ "$MEM_TOTAL" -lt 524288 ] 2>/dev/null; then
		netdev_target=2048
		somaxconn_target=512
		syn_target=1024
	else
		netdev_target=4096
		somaxconn_target=1024
		syn_target=2048
	fi

	sb_sysctl_raise net.core.netdev_max_backlog "$netdev_target"
	sb_sysctl_raise net.core.somaxconn "$somaxconn_target"
	sb_sysctl_raise net.ipv4.tcp_max_syn_backlog "$syn_target"

	if [ -s "$SB_CHANGED" ]; then
		echo "SmartBoost：已应用并验证当前内核支持的内存自适应队列优化参数。"
	else
		echo "SmartBoost：当前环境无需修改参数，或内核不支持可调整的目标参数。"
	fi
}
