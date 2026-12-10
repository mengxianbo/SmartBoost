#!/bin/sh

SB_STATE=/var/run/smartboost
SB_BACKUP="$SB_STATE/sysctl.before"

sb_rollback() {
	[ -r "$SB_BACKUP" ] || {
		echo "SmartBoost: no saved sysctl snapshot found."
		return 0
	}
	while IFS=' ' read -r key value; do
		[ -n "$key" ] || continue
		path="/proc/sys/$(echo "$key" | tr '.' '/')"
		[ -w "$path" ] || continue
		printf '%s\n' "$value" > "$path" 2>/dev/null || true
	done < "$SB_BACKUP"
	rm -f "$SB_STATE/sysctl.changed" "$SB_STATE/sysctl.before"
	echo "SmartBoost: rollback completed for restorable saved sysctl values."
}
