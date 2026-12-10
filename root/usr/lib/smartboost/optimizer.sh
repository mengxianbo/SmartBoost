#!/bin/sh

SB_STATE=/var/run/smartboost
SB_BACKUP="$SB_STATE/sysctl.before"
SB_CHANGED="$SB_STATE/sysctl.changed"

sb_sysctl_set() {
	key="$1"
	value="$2"
	path="/proc/sys/$(echo "$key" | tr '.' '/')"
	[ -r "$path" ] && [ -w "$path" ] || return 0
	grep -Fqx "$key " "$SB_CHANGED" 2>/dev/null && return 0
	old="$(cat "$path" 2>/dev/null)" || return 0
	# Save the original value before the first change. Never overwrite an earlier snapshot.
	if ! grep -Fq "$key " "$SB_BACKUP" 2>/dev/null; then
		printf '%s %s\n' "$key" "$old" >> "$SB_BACKUP"
	fi
	if printf '%s\n' "$value" > "$path" 2>/dev/null; then
		printf '%s %s\n' "$key" "$value" >> "$SB_CHANGED"
	fi
}

sb_apply() {
	mkdir -p "$SB_STATE"
	: > "$SB_CHANGED"
	# Conservative baseline: only tune values that exist and can be restored.
	# Do not force congestion-control modules or alter interface/offload settings.
	sb_sysctl_set net.ipv4.tcp_syncookies 1
	sb_sysctl_set net.ipv4.tcp_timestamps 1
	sb_sysctl_set net.ipv4.tcp_sack 1
	sb_sysctl_set net.core.netdev_max_backlog 4096
	sb_sysctl_set net.core.somaxconn 1024
	sb_sysctl_set net.ipv4.tcp_max_syn_backlog 2048
	echo "SmartBoost: applied supported conservative sysctl settings."
}
