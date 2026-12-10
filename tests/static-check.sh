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

echo "SmartBoost static checks passed."
