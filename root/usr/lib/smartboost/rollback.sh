#!/bin/sh

SB_STATE=/var/run/smartboost
SB_CHANGED="$SB_STATE/sysctl.changed"

sb_rollback() {
	[ -r "$SB_CHANGED" ] || {
		echo "SmartBoost: no active SmartBoost changes found."
		return 0
	}
	restored=0
	skipped=0
	while IFS=' ' read -r key original applied; do
		[ -n "$key" ] || continue
		path="/proc/sys/$(echo "$key" | tr '.' '/')"
		[ -r "$path" ] && [ -w "$path" ] || {
			skipped=$((skipped + 1))
			continue
		}
		current="$(cat "$path" 2>/dev/null)"
		# Do not overwrite administrator or another service's later change.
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
	echo "SmartBoost: rollback finished; restored=$restored skipped=$skipped."
}
