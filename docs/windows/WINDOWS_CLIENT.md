# LEYER VPN — Windows 11 x64

The Windows client uses the Flutter desktop UI with a native Windows process bridge, the sing-box core, and the Wintun userspace tunnel adapter.

## What the Windows build does

- Stores the imported sing-box configuration under the current Windows user's Local AppData directory, encrypted at rest with Windows DPAPI (current-user scope). A decrypted runtime copy is created only for startup validation and core launch, then deleted after the TUN adapter is active.
- Converts the Android-generated TUN section for Windows: removes Android package filters and Android-only platform options, sets the Wintun interface name to `LEYER VPN`, enables automatic routes and strict routing, and enables outbound interface detection to avoid routing the VPN server connection back into the tunnel.
- Validates the configuration with `sing-box check` before connecting.
- Requests elevation through the normal Windows UAC prompt only when starting the TUN tunnel.
- Reports Connected only after the sing-box process remains alive and the named `LEYER VPN` network adapter appears.
- Streams Starting / Started / Stopping / Stopped events to Flutter and includes core error text on failed startup.
- Keeps the sing-box diagnostic log at `%LOCALAPPDATA%\LEYER VPN\sing-box.log`.

## Requirements

- Windows 11 x64.
- An active subscription or imported sing-box server configuration containing a TUN inbound and a working outbound.
- Permission to approve the UAC prompt when connecting.
- Network access to the configured server.

## Install

Use `LEYER-VPN-Setup-x64.exe` from the Windows workflow artifact. The installer is per-user and does not require administrator rights to install. Windows asks for elevation when the VPN tunnel is started.

## First connection

1. Open LEYER VPN.
2. Import your server subscription or sing-box JSON configuration.
3. Build/save the configuration in the app.
4. Press the shield/connect button and approve the Windows UAC prompt.
5. The status changes to Connected only after the Wintun adapter appears.

A configuration that contains only a local HTTP/SOCKS proxy and no TUN inbound is not a full-device VPN and is rejected by the Windows backend.

## Diagnostics

- Log: `%LOCALAPPDATA%\LEYER VPN\sing-box.log`
- Saved configuration: `%LOCALAPPDATA%\LEYER VPN\config.json`
- The backend runs `sing-box check` before every start. A rejected config reports the sing-box diagnostic output in the app.
- If the adapter does not appear, verify that `wintun.dll` is next to `lxbox.exe`, that the UAC prompt was approved, and that Windows security software did not quarantine the core or DLL.

## Current release validation boundary

CI verifies source integrity, Flutter/C++ compilation, sing-box executable startup/version, Wintun archive checksum, sing-box TUN configuration parsing, and installer creation. GitHub-hosted CI cannot prove live routing through a real remote server on a user's Windows network. A final release must still be exercised on a physical Windows 11 machine with a reachable server: check the public egress IP, DNS resolver, IPv4/IPv6 behavior, route restoration after disconnect, and reconnection after network changes.

No VPN server endpoint or private key is hard-coded into the app. A real subscription/configuration is required; the client does not invent or silently trust public endpoints.
