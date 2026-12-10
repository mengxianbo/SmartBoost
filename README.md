# SmartBoost

SmartBoost is an adaptive performance-tuning LuCI application for OpenWrt.

## Goals

- Detect OpenWrt release, kernel, CPU architecture, memory, interfaces and virtualization/container hints.
- Select only optimizations supported by the running kernel and available privileges.
- Apply conservative, reversible network and system tuning.
- Preserve the existing network topology, firewall, DHCP and DNS configuration.
- Keep a snapshot of values changed by SmartBoost and provide rollback.
- Support x86_64, aarch64/ARM64 and 32-bit ARM where the target OpenWrt build supports the package dependencies.

## Status

**Development / experimental. Not a stable release.** Hardware coverage, kernel behavior and package builds still require testing on real devices.

## Safety model

SmartBoost does not change WAN/LAN addresses, routes, firewall rules, DNS configuration, offload settings, CPU frequency governors or IRQ affinity automatically. It only changes a small allowlist of runtime sysctl values when the kernel exposes the setting and the current value can be backed up. Unsupported settings are skipped. Rollback restores the captured values.

No universal setting guarantees higher throughput. The optimizer uses conservative values and must be benchmarked on each device.

## Package layout

This repository is an OpenWrt package feed-style source tree. Build it with the matching OpenWrt SDK or include it in an OpenWrt build.

## Install

A release package will be provided after CI and device testing. Do not install development snapshots on production routers.

## License

Apache-2.0
