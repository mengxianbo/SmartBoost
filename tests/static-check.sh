#!/bin/sh
set -eu

ROOT="$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)"
for file in \
	"$ROOT/root/usr/sbin/smartboost" \
	"$ROOT/root/usr/lib/smartboost/detect.sh" \
	"$ROOT/root/usr/lib/smartboost/optimizer.sh" \
	"$ROOT/root/usr/lib/smartboost/rollback.sh" \
	"$ROOT/root/etc/init.d/smartboost" \
	"$ROOT/root/etc/uci-defaults/90-smartboost"; do
	sh -n "$file"
done

if command -v luac >/dev/null 2>&1; then
	luac -p "$ROOT/luasrc/controller/smartboost.lua"
fi

# Exercise optimizer and rollback against a temporary fake procfs tree.
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT HUP INT TERM
export SB_STATE="$TMP/state"
export SB_PROC_ROOT="$TMP/proc"
mkdir -p "$SB_PROC_ROOT/net/core" "$SB_PROC_ROOT/net/ipv4"
printf '100\n' > "$SB_PROC_ROOT/net/core/netdev_max_backlog"
printf '128\n' > "$SB_PROC_ROOT/net/core/somaxconn"
printf '256\n' > "$SB_PROC_ROOT/net/ipv4/tcp_max_syn_backlog"
MEM_TOTAL=1048576
. "$ROOT/root/usr/lib/smartboost/optimizer.sh"
. "$ROOT/root/usr/lib/smartboost/rollback.sh"
sb_apply >/dev/null
[ "$(cat "$SB_PROC_ROOT/net/core/netdev_max_backlog")" = "4096" ]
[ "$(cat "$SB_PROC_ROOT/net/core/somaxconn")" = "1024" ]
[ "$(cat "$SB_PROC_ROOT/net/ipv4/tcp_max_syn_backlog")" = "2048" ]
[ "$(wc -l < "$SB_STATE/sysctl.changed" | tr -d ' ')" = "3" ]

# A later administrator change must survive rollback.
printf '777\n' > "$SB_PROC_ROOT/net/core/somaxconn"
sb_rollback >/dev/null
[ "$(cat "$SB_PROC_ROOT/net/core/netdev_max_backlog")" = "100" ]
[ "$(cat "$SB_PROC_ROOT/net/core/somaxconn")" = "777" ]
[ "$(cat "$SB_PROC_ROOT/net/ipv4/tcp_max_syn_backlog")" = "256" ]
[ ! -e "$SB_STATE/sysctl.changed" ]

echo "SmartBoost static and rollback tests passed."
