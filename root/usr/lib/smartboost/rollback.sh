#!/bin/sh

SB_STATE=${SB_STATE:-/var/run/smartboost}
SB_PROC_ROOT=${SB_PROC_ROOT:-/proc/sys}
SB_CHANGED="$SB_STATE/sysctl.changed"

sb_rollback() {
	[ -r "$SB_CHANGED" ] || {
		echo "SmartBoost：没有发现需要恢复的优化记录。"
		return 0
	}
	restored=0
	skipped=0
	while IFS=' ' read -r key original applied; do
		[ -n "$key" ] || continue
		path="$SB_PROC_ROOT/$(echo "$key" | tr '.' '/')"
		[ -r "$path" ] && [ -w "$path" ] || {
			skipped=$((skipped + 1))
			continue
		}
		current="$(cat "$path" 2>/dev/null)"
		if [ "$current" = "$applied" ]; then
			if printf '%s\n' "$original" > "$path" 2>/dev/null; then
				restored=$((restored + 1))
			else
				skipped=$((skipped + 1))
			fi
		else
			skipped=$((skipped + 1))
		fi
	done < "$SB_CHANGED"
	rm -f "$SB_STATE/sysctl.changed" "$SB_STATE/sysctl.before"
	echo "SmartBoost：回滚完成，已恢复 $restored 项，跳过 $skipped 项（参数已变化或不可写）。"
}
