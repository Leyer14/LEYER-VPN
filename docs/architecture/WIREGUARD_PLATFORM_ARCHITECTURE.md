# LEYER VPN — WireGuard platform architecture

Status: foundation / implementation plan. This document is not a claim that the WireGuard tunnel is already integrated or tested.

## Product rules
- The tunnel must carry real user traffic. UI state is derived from native tunnel state and verified connectivity, never from a button press alone.
- WireGuard is the primary tunnel protocol. OpenVPN is out of scope until there is a concrete compatibility requirement.
- No paid SDKs, APIs, cloud control planes, analytics, ads, or mandatory subscription services.
- No private keys, preshared keys, or full client configuration files are committed to Git.
- An empty or unhealthy server registry is displayed as unavailable; the client must not fabricate locations or uptime.
- A free app does not imply free, unlimited, or permanently available exit infrastructure.

## Target architecture

### Shared Flutter layer
Flutter owns presentation, localization (Russian / English), server selection, import/export UX, diagnostics UI, and a platform-neutral tunnel state model.

The Dart layer talks to a narrow VpnPlatform contract:
- prepare() — request platform authorization / consent.
- connect(serverId) — start a native tunnel using a locally provisioned WireGuard profile.
- disconnect() — stop and release the native tunnel.
- watchState() — native state events.
- readStatistics() — counters from the native tunnel where supported.

States: disconnected, authorizing, connecting, connected, reconnecting, disconnecting, failed. connected is only emitted after native backend reports an active tunnel. A separate reachability check may show limited without falsely changing tunnel state.

### Android
- Android 8.0+ (the current Android project minimum SDK is 24).
- Keep the existing Kotlin VpnService + sing-box/libbox runtime as the single TUN owner. The app already parses WireGuard INI profiles and maps WireGuard endpoints into sing-box configuration; sing-box's WireGuard endpoint is the intended Android WireGuard data plane for this codebase.
- Do not start a second GoBackend VpnService alongside the existing BoxVpnService: Android permits only one active VPN service per user/profile, so the two backends would conflict. A migration to the official standalone WireGuard backend would require replacing, not layering over, the current tunnel lifecycle.
- Keep profile secrets out of logs and public registry files. Move persisted client profile material behind platform-protected storage as the storage layer is hardened.
- Always-on / lockdown are OS-managed capabilities and depend on Android version and user settings.
- Still required: verify IPv4 and IPv6 routing, DNS configuration, reconnect on network changes, service teardown, and traffic counters on physical devices. Successful compilation alone does not prove a live WireGuard tunnel.

### iOS
- iOS 15+.
- Flutter remains the UI; a separate Swift Packet Tunnel Provider target uses Apple NetworkExtension.
- Use WireGuardKit / WireGuard Apple tunnel implementation in the NEPacketTunnelProvider.
- Persist tunnel configuration through NETunnelProviderManager and Keychain access groups.
- Entitlements, provisioning, signing, and Apple Developer distribution are required for device installation / App Store release. A Windows or Linux CI runner cannot sign or validate the final iOS app; Xcode on macOS is required.
- includeAllNetworks / on-demand behavior and kill-switch-like behavior are subject to iOS API and entitlement limitations.

### Windows 11 x64 (active target)
- Android and iOS work is paused; the current release target is Windows 11 x64 only.
- Flutter desktop UI is hosted by the standard Windows runner. A C++ MethodChannel/EventChannel bridge owns the Windows tunnel process lifecycle.
- sing-box is the Windows data plane and Wintun is the TUN adapter. The Windows build bundles the x64 sing-box core and checksum-verified Wintun DLL.
- The Windows config adapter removes Android package filters and Android-only platform options, sets the adapter name to `LEYER VPN`, enables automatic routing / strict routing, and enables outbound interface detection to prevent a routing loop.
- UAC elevation is requested only when starting the TUN tunnel. The app itself installs per-user.
- `Connected` is emitted only after the sing-box process remains alive and the named Wintun adapter appears. The native status stream also reports start / stop failures with core diagnostics.
- Still required before production: physical Windows 11 traffic tests for egress IP, DNS, IPv4/IPv6 leak behavior, network handover, route restoration, and clean stop. Adapter presence alone does not prove that the remote server is reachable.

## Server directory and provisioning
The public registry contains metadata only. Client private keys are generated on the device. A server must be provisioned by an operator and have a matching peer public key before it can be offered. Registry entries must be health-checked and carry a last-checked timestamp. Ping and health are measurements, not guarantees.

A registry record may contain: stable id, country ISO code, city, display name; WireGuard endpoint host and UDP port; server public key; assigned client address(es), DNS resolver, MTU; supported IP families and status metadata.

Never publish a server's private key. Never reuse one client private key across users. A signed registry update mechanism is preferred before remote updates are enabled. The initial committed registry is intentionally empty until a server endpoint and operator authorization are available.

## Privacy and security
- No browsing history, DNS query logging, ad trackers, or telemetry by default.
- Diagnostics redact endpoint credentials, private keys, and user traffic.
- Imported profiles are treated as secrets; do not write them to logs or crash reports.
- DNS leak tests and external IP checks are verification tools, not proof of all threat models.
- Kill switch is reported as available only when the OS actually enforces it.

## Acceptance gates
A platform is not called production-ready until:
1. native backend starts and stops a real WireGuard tunnel;
2. observed public egress IP matches the selected exit;
3. DNS requests use the configured resolver and leak checks pass;
4. IPv4 and IPv6 behavior is explicitly tested (IPv6 routed or intentionally blocked without leak);
5. network handover and reconnect work;
6. process termination / device restart leaves no stale routes or phantom connected state;
7. tests are run on physical devices and results are recorded.

## Migration from current code
The current repository is a Flutter client built around sing-box / libbox. The active implementation path is the Windows desktop runner with a native C++ lifecycle bridge, sing-box core, Wintun adapter, per-user config storage, UAC elevation on connect, and native status events. The Android and iOS targets are paused. The Windows backend is still under validation and must not be called production-ready until real traffic and route cleanup are tested on Windows 11.
