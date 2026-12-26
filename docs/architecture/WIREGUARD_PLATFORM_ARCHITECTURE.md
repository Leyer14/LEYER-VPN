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
- Android 8.0+.
- Kotlin VpnService lifecycle and foreground notification.
- Integrate the official WireGuard Android tunnel backend (wireguard-android / GoBackend) rather than adapting Android-specific sing-box service code.
- Use VpnService.prepare() for consent, GoBackend for tunnel lifecycle, and Android Keystore-backed encryption for stored profile material where practical.
- Always-on / lockdown are OS-managed capabilities and depend on Android version and user settings.
- Verify IPv4 and IPv6 routing, DNS configuration, reconnect on network changes, service teardown, and traffic counters on physical devices.

### iOS
- iOS 15+.
- Flutter remains the UI; a separate Swift Packet Tunnel Provider target uses Apple NetworkExtension.
- Use WireGuardKit / WireGuard Apple tunnel implementation in the NEPacketTunnelProvider.
- Persist tunnel configuration through NETunnelProviderManager and Keychain access groups.
- Entitlements, provisioning, signing, and Apple Developer distribution are required for device installation / App Store release. A Windows or Linux CI runner cannot sign or validate the final iOS app; Xcode on macOS is required.
- includeAllNetworks / on-demand behavior and kill-switch-like behavior are subject to iOS API and entitlement limitations.

### Windows (future)
- Separate native Windows tunnel backend; Android VpnService and iOS NetworkExtension are not reusable.
- Evaluate official WireGuard for Windows service / embeddable tunnel APIs. Keep this isolated behind the same Flutter contract.
- No Windows build is considered a working VPN until routes, DNS, IPv4/IPv6, reconnect, stop cleanup, and traffic are tested on Windows 11.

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
The current repository is a Flutter client built around sing-box / libbox and contains WireGuard protocol parsing / sing-box endpoint support. That is not equivalent to a dedicated native WireGuard tunnel backend. The migration must keep the existing UI and import functionality where reusable, introduce a platform contract, then replace the Android tunnel lifecycle and add the iOS Packet Tunnel extension. The existing Windows bridge remains experimental and must not be presented as production-ready.
