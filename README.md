# SmartBoost

SmartBoost is an adaptive performance-tuning LuCI application for OpenWrt.

## Goals

- Identify OpenWrt releases and common OpenWrt-derived distributions, kernel, CPU architecture, init system, memory, physical/virtual/container runtime (PVE/KVM/QEMU, VMware, VirtualBox, Hyper-V, Xen, LXC, Docker and Podman where detectable), interfaces and drivers. Detection is capability-based; unavailable or hidden host information is reported as unknown rather than guessed.\n- Distinguish main-router candidates from bypass-router/default-gateway candidates using the active WAN interface and default route; role detection is advisory and never rewrites network configuration.
- Inspect the WAN link, negotiated interface speed, MTU, link state, interface error/drop counters, CPU frequency and network soft-interrupt counters.
- Select only optimizations supported by the running kernel and available privileges.
- Apply conservative, reversible network and system tuning.
- Preserve the existing network topology, firewall, DHCP and DNS configuration.
- Keep a snapshot of values changed by SmartBoost and provide rollback.
- Support x86_64, aarch64/ARM64 and 32-bit ARM where the target OpenWrt build supports the package dependencies.

## Status

**Development / experimental. Not a stable release.** Hardware coverage, kernel behavior and package builds still require testing on real devices.

## Safety model

The diagnostic report is read-only. The explicit `smartboost benchmark SERVER [SECONDS]` command generates iperf3 traffic to a server you control, measures upload, download and simultaneous bidirectional throughput before and after the candidate tuning, and automatically rolls back unless all measured directions improve by at least 2%. This is a router-originated A/B test, not a true forwarded LAN-client benchmark. For LAN-to-WAN forwarding, place wired iperf3 endpoints on both sides of the router. Neither mode changes WAN/LAN addresses, routes, firewall rules, DNS configuration, offload settings, CPU governors or IRQ affinity. It only changes a small allowlist of runtime sysctl values when the kernel exposes the setting and the current value can be backed up. Unsupported settings are skipped.

The optimizer only raises values below its conservative RAM-based target; it never lowers a higher existing value. After writing, it reads the value back and records the observed result. Rollback restores a value only when it still matches the value SmartBoost applied, so a later administrator change is not overwritten. The snapshot is runtime state under `/var/run/smartboost`; a reboot clears it, while runtime sysctl values also return to the system's boot-time configuration.

The LuCI manual apply action works when the main service is enabled, even if automatic startup application is disabled. The `auto_apply` option controls only boot/service startup behavior.

No universal setting guarantees higher throughput. The optimizer uses conservative values and must be benchmarked on each device.

## Throughput A/B benchmark\n\nInstall `iperf3` and `jsonfilter` on the router, start `iperf3 -s` on a reachable server you control, then run `smartboost benchmark SERVER [SECONDS]` (5-30 seconds). The command measures router-originated upload and download before and after the existing conservative sysctl candidate tuning. It keeps changes only when both directions improve by at least 2%; otherwise it invokes rollback. This generates real traffic and consumes bandwidth. It is not a forwarded LAN-client benchmark: true LAN-to-WAN forwarding requires wired iperf3 endpoints on both sides of the router. A single A/B run is noisy and must be repeated under controlled conditions.\n\nThe current candidate optimizer remains deliberately limited to three queue/backlog sysctls; no CPU overclock, IRQ affinity, offload changes, forced BBR, or WAN/LAN/firewall/DNS changes are made. The benchmark does not yet autonomously tune those subsystems.\n\n## Throughput A/B benchmark\n\nInstall `iperf3` (3.7 or later with `--bidir`) and `jsonfilter` on the router. Start `iperf3 -s` on a reachable server you control, then run `smartboost benchmark SERVER [SECONDS]` (5-30 seconds). The test uses real bandwidth; run it on an otherwise idle wired path. It captures per-core CPU busy percentage, softnet dropped/time_squeeze deltas and interface packet/error/drop deltas during the post-tuning load. Existing SmartBoost changes must be rolled back before a new A/B run. A single run is noisy and should be repeated.\n\nThe candidate optimizer is still deliberately conservative and currently adjusts only three RAM-tiered queue/backlog sysctls. It does not yet dynamically tune IRQ affinity, offloads, CPU frequency or congestion control. A positive A/B result is required before retaining those candidate settings.\n\n## Tests

GitHub Actions runs shell and Lua syntax checks plus a behavioral test using a temporary fake procfs tree. The behavioral test verifies RAM-based queue tuning and confirms rollback does not overwrite a later administrator change. These tests do not replace OpenWrt SDK builds or real-device/network testing.

## Package layout

This repository is an OpenWrt package feed-style source tree. Build it with the matching OpenWrt SDK or include it in an OpenWrt build.

## Install

A release package will be provided after SDK build and device testing. Do not install development snapshots on production routers.

## License

MIT
