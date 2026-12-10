#!/bin/sh

SB_STATE=/var/run/smartboost
SB_BACKUP="$SB_STATE/sysctl.before"
SB_CHANGED="$SB_STATE/sysctl.changed"

sb_sysctl_raise() {
	key="$1"
	target="$2"
	path="/proc/sys/$(echo "$key" | tr '.' '/')"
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
		printf '%s %s\n' "$key" "$target" >> "$SB_CHANGED"
	fi
}

sb_apply() {
	mkdir -p "$SB_STATE"
	: > "$SB_CHANGED"

	# Scale queue ceilings by detected RAM. Only raise lower existing values;
	# never reduce a value configured by the administrator.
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
	echo "SmartBoost: applied supported RAM-aware queue tuning; existing higher values were preserved."
}
