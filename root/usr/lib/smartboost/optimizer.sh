#!/bin/sh

SB_STATE=/var/run/smartboost
SB_BACKUP="$SB_STATE/sysctl.before"
SB_CHANGED="$SB_STATE/sysctl.changed"

sb_sysctl_raise() {
	key="$1"
	target="$2"
	path="/proc/sys/$(echo "$key" | tr '.' '/')"
	[ -r "$path" ] && [ -w "$path" ] || return 0
	# Keep the first snapshot and do not overwrite a setting already managed
	# during this run. This preserves a reliable rollback point.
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
		# Record old and observed applied values. Rollback only restores a
		# value if it is still equal to SmartBoost's applied value.
		printf '%s %s %s\n' "$key" "$old" "$actual" >> "$SB_CHANGED"
		if [ "$actual" -ne "$target" ] 2>/dev/null; then
			echo "SmartBoost: kernel accepted $key=$actual (requested $target)."
		fi
	fi
}

sb_apply() {
	mkdir -p "$SB_STATE"
	: >> "$SB_BACKUP"
	: >> "$SB_CHANGED"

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

	if [ -s "$SB_CHANGED" ]; then
		echo "SmartBoost: applied and verified supported RAM-aware queue tuning."
	else
		echo "SmartBoost: no supported sysctl values required changes."
	fi
}
