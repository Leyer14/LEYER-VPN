# Provisioning a LEYER VPN WireGuard exit node

This repository does not ship public VPN endpoints or private keys. Run the bootstrap only on a VPS you own or are explicitly authorized to administer.

## Requirements

- Ubuntu 22.04 or 24.04, fresh VPS, root/sudo access.
- A public IPv4 address or DNS name.
- Provider firewall permits inbound UDP 51820.
- The VPS provider permits forwarding/NAT and WireGuard traffic.

## Install

Copy `server/scripts/bootstrap-wireguard-exit-node.sh` to the VPS and run:

```bash
sudo bash bootstrap-wireguard-exit-node.sh DE Frankfurt vpn.example.com
```

Replace the country code, city and endpoint with the actual VPS location and public hostname/IP. The script installs WireGuard, enables IPv4 forwarding, configures NAT, enables `wg-quick@wg0`, and creates one client peer.

## Generated files

- `/root/leyer-vpn-client.conf` — client configuration containing a **private key**. Keep secret; transfer securely to the device and never commit it.
- `/root/leyer-vpn-registry-entry.json` — public server metadata and server public key only. It contains no private keys.
- `/etc/wireguard/wg0.conf` — server configuration, mode 0600.

Import the client `.conf` into LEYER VPN using the app's existing WireGuard configuration import flow. The registry entry is for the public server catalog; it is not a substitute for the client configuration.

## Verify the server

```bash
sudo wg show wg0
sudo systemctl status wg-quick@wg0 --no-pager
sudo ss -lunp | grep 51820
```

After the client connects, `wg show` should display a recent handshake and increasing transfer counters. Test the public IP from the connected device; it should match the VPS egress IP.

## Important limits

- This creates one real exit node only after it is run on a reachable VPS. It does not create hosting or free bandwidth.
- A cloud firewall/security group may need a separate UDP/51820 rule.
- The current bootstrap provisions IPv4 NAT only. IPv6 is deliberately marked unsupported until a real IPv6 route and firewall policy are configured and tested.
- One client peer is generated for initial setup. For multiple devices, generate a unique key pair per device and register a separate peer; never reuse one private key across users/devices.
- Do not expose `/root/leyer-vpn-client.conf` in logs, screenshots, issue trackers, CI artifacts or the public repository.
