# LEYER VPN server operations

A functioning VPN exit requires a real machine with a reachable public IP, an installed WireGuard server, firewall rules, forwarding, and a provisioned peer. The mobile app cannot create an exit node merely by listing a country.

## No-cost policy
The project may use a genuinely free and permitted server when its operator explicitly allows VPN exit traffic and provides stable WireGuard peer provisioning. Free trials, time-limited paid credits, shared credentials of unknown origin, and random public endpoints are not acceptable production infrastructure.

There is no guarantee that a free host will provide unlimited traffic, stable uptime, or all requested countries. A location is displayed as selectable only while its endpoint is configured and its health check is recent.

## Provisioning checklist
1. Operator controls the host and authorizes VPN use.
2. Install a supported WireGuard server package from the OS distribution.
3. Enable forwarding and narrowly scoped firewall/NAT rules.
4. Generate server private key on the server; never copy it to the client registry.
5. Generate a unique client keypair on each device.
6. Add the client's public key as a peer; deliver only the client profile to that device over a protected channel.
7. Verify handshake, transferred bytes, external egress IP, DNS, IPv4, and IPv6 policy.
8. Rotate/revoke peer keys when a device is removed.

## Current registry state
servers/registry.json intentionally contains zero servers. No verified operator-authorized WireGuard exit nodes or client provisioning service are currently configured. This is safer than publishing invented or untrusted servers.
