#!/usr/bin/env bash
set -Eeuo pipefail

# Provision one LEYER VPN WireGuard exit node on a fresh Ubuntu 22.04/24.04 VPS.
# Usage: sudo bash bootstrap-wireguard-exit-node.sh DE Frankfurt vpn.example.com
# The client private key is written only to /root/leyer-vpn-client.conf (0600).
# Never commit that file or copy its PrivateKey into the public registry.

if [[ ${EUID} -ne 0 ]]; then
  echo "Run as root: sudo bash $0 COUNTRY_CODE CITY PUBLIC_ENDPOINT" >&2
  exit 1
fi
if [[ $# -ne 3 ]]; then
  echo "Usage: $0 COUNTRY_CODE CITY PUBLIC_ENDPOINT" >&2
  exit 2
fi

COUNTRY="$1"
CITY="$2"
ENDPOINT="$3"
if [[ ! "$COUNTRY" =~ ^[A-Z]{2}$ ]]; then
  echo "COUNTRY_CODE must be ISO-3166 alpha-2, e.g. DE." >&2; exit 2
fi
if [[ ! "$ENDPOINT" =~ ^[A-Za-z0-9.-]+$ ]]; then
  echo "PUBLIC_ENDPOINT must be an IPv4 address or DNS hostname (no scheme/port)." >&2; exit 2
fi
CITY_PATTERN='^[A-Za-z0-9][A-Za-z0-9 .-]*$'
if [[ ! "$CITY" =~ $CITY_PATTERN ]]; then
  echo "CITY must use plain Latin letters, digits, spaces, dots or hyphens." >&2
  exit 2
fi

export DEBIAN_FRONTEND=noninteractive
apt-get update
apt-get install -y wireguard-tools iptables curl python3

WAN_IF="$(ip -4 route show default | awk 'NR==1 {print $5}')"
if [[ -z "$WAN_IF" ]]; then echo "Cannot detect default-route interface." >&2; exit 1; fi

install -d -m 700 /etc/wireguard
umask 077
if [[ ! -s /etc/wireguard/server.key ]]; then
  wg genkey | tee /etc/wireguard/server.key | wg pubkey > /etc/wireguard/server.pub
fi
if [[ ! -s /etc/wireguard/client.key ]]; then
  wg genkey | tee /etc/wireguard/client.key | wg pubkey > /etc/wireguard/client.pub
fi

SERVER_PRIVATE="$(cat /etc/wireguard/server.key)"
SERVER_PUBLIC="$(cat /etc/wireguard/server.pub)"
CLIENT_PRIVATE="$(cat /etc/wireguard/client.key)"
CLIENT_PUBLIC="$(cat /etc/wireguard/client.pub)"

cat > /etc/sysctl.d/99-leyer-wireguard.conf <<'SYSCTL'
net.ipv4.ip_forward=1
net.ipv6.conf.all.forwarding=1
SYSCTL
sysctl --system >/dev/null

cat > /etc/wireguard/wg0.conf <<EOF
[Interface]
Address = 10.77.0.1/24
ListenPort = 51820
PrivateKey = $SERVER_PRIVATE
PostUp = iptables -A FORWARD -i wg0 -j ACCEPT; iptables -A FORWARD -o wg0 -j ACCEPT; iptables -t nat -A POSTROUTING -o $WAN_IF -j MASQUERADE
PostDown = iptables -D FORWARD -i wg0 -j ACCEPT; iptables -D FORWARD -o wg0 -j ACCEPT; iptables -t nat -D POSTROUTING -o $WAN_IF -j MASQUERADE

[Peer]
PublicKey = $CLIENT_PUBLIC
AllowedIPs = 10.77.0.2/32
EOF
chmod 600 /etc/wireguard/wg0.conf
systemctl enable --now wg-quick@wg0
if command -v ufw >/dev/null 2>&1 && ufw status | grep -q "Status: active"; then
  ufw allow 51820/udp
fi

cat > /root/leyer-vpn-client.conf <<EOF
[Interface]
PrivateKey = $CLIENT_PRIVATE
Address = 10.77.0.2/32
DNS = 1.1.1.1

[Peer]
PublicKey = $SERVER_PUBLIC
Endpoint = $ENDPOINT:51820
AllowedIPs = 0.0.0.0/0
PersistentKeepalive = 25
EOF
chmod 600 /root/leyer-vpn-client.conf

PUBLIC_IP="$(curl -4fsS --max-time 8 https://api.ipify.org || true)"
if [[ -z "$PUBLIC_IP" ]]; then PUBLIC_IP="$ENDPOINT"; fi
SERVER_ID="$(printf '%s-%s' "$COUNTRY" "$CITY" | tr '[:upper:]' '[:lower:]' | sed -E 's/[^a-z0-9]+/-/g; s/^-|-$//g')"
cat > /root/leyer-vpn-registry-entry.json <<EOF
{
  "id": "$SERVER_ID",
  "country": "$COUNTRY",
  "city": "$CITY",
  "name": "LEYER VPN $CITY",
  "endpoint": "$ENDPOINT",
  "port": 51820,
  "public_key": "$SERVER_PUBLIC",
  "addresses": ["10.77.0.2/32"],
  "dns": ["1.1.1.1"],
  "enabled": true,
  "supports_ipv4": true,
  "supports_ipv6": false
}
EOF
chmod 600 /root/leyer-vpn-registry-entry.json

echo
echo "WireGuard exit node installed."
echo "Server public IP detected: $PUBLIC_IP"
echo "Endpoint: $ENDPOINT:51820/UDP"
echo "Server public key: $SERVER_PUBLIC"
echo "Client config (contains a private key): /root/leyer-vpn-client.conf"
echo "Public registry entry (NO private keys): /root/leyer-vpn-registry-entry.json"
echo "Check: wg show wg0"
echo "IMPORTANT: allow inbound UDP/51820 in your VPS provider firewall."

if [[ ! "$CITY" =~ $CITY_PATTERN ]]; then
  echo "CITY must use plain Latin letters, digits, spaces, dots or hyphens." >&2
  exit 2
fi

export DEBIAN_FRONTEND=noninteractive
apt-get update
apt-get install -y wireguard-tools iptables curl python3

WAN_IF="$(ip -4 route show default | awk 'NR==1 {print $5}')"
if [[ -z "$WAN_IF" ]]; then echo "Cannot detect default-route interface." >&2; exit 1; fi

install -d -m 700 /etc/wireguard
umask 077
if [[ ! -s /etc/wireguard/server.key ]]; then
  wg genkey | tee /etc/wireguard/server.key | wg pubkey > /etc/wireguard/server.pub
fi
if [[ ! -s /etc/wireguard/client.key ]]; then
  wg genkey | tee /etc/wireguard/client.key | wg pubkey > /etc/wireguard/client.pub
fi

SERVER_PRIVATE="$(cat /etc/wireguard/server.key)"
SERVER_PUBLIC="$(cat /etc/wireguard/server.pub)"
CLIENT_PRIVATE="$(cat /etc/wireguard/client.key)"
CLIENT_PUBLIC="$(cat /etc/wireguard/client.pub)"

cat > /etc/sysctl.d/99-leyer-wireguard.conf <<'SYSCTL'
net.ipv4.ip_forward=1
net.ipv6.conf.all.forwarding=1
SYSCTL
sysctl --system >/dev/null

cat > /etc/wireguard/wg0.conf <<EOF
[Interface]
Address = 10.77.0.1/24
ListenPort = 51820
PrivateKey = $SERVER_PRIVATE
PostUp = iptables -A FORWARD -i wg0 -j ACCEPT; iptables -A FORWARD -o wg0 -j ACCEPT; iptables -t nat -A POSTROUTING -o $WAN_IF -j MASQUERADE
PostDown = iptables -D FORWARD -i wg0 -j ACCEPT; iptables -D FORWARD -o wg0 -j ACCEPT; iptables -t nat -D POSTROUTING -o $WAN_IF -j MASQUERADE

[Peer]
PublicKey = $CLIENT_PUBLIC
AllowedIPs = 10.77.0.2/32
EOF
chmod 600 /etc/wireguard/wg0.conf
systemctl enable --now wg-quick@wg0
if command -v ufw >/dev/null 2>&1 && ufw status | grep -q "Status: active"; then
  ufw allow 51820/udp
fi

cat > /root/leyer-vpn-client.conf <<EOF
[Interface]
PrivateKey = $CLIENT_PRIVATE
Address = 10.77.0.2/32
DNS = 1.1.1.1

[Peer]
PublicKey = $SERVER_PUBLIC
Endpoint = $ENDPOINT:51820
AllowedIPs = 0.0.0.0/0
PersistentKeepalive = 25
EOF
chmod 600 /root/leyer-vpn-client.conf

PUBLIC_IP="$(curl -4fsS --max-time 8 https://api.ipify.org || true)"
if [[ -z "$PUBLIC_IP" ]]; then PUBLIC_IP="$ENDPOINT"; fi
SERVER_ID="$(printf '%s-%s' "$COUNTRY" "$CITY" | tr '[:upper:]' '[:lower:]' | sed -E 's/[^a-z0-9]+/-/g; s/^-|-$//g')"
cat > /root/leyer-vpn-registry-entry.json <<EOF
{
  "id": "$SERVER_ID",
  "country": "$COUNTRY",
  "city": "$CITY",
  "name": "LEYER VPN $CITY",
  "endpoint": "$ENDPOINT",
  "port": 51820,
  "public_key": "$SERVER_PUBLIC",
  "addresses": ["10.77.0.2/32"],
  "dns": ["1.1.1.1"],
  "enabled": true,
  "supports_ipv4": true,
  "supports_ipv6": false
}
EOF
chmod 600 /root/leyer-vpn-registry-entry.json

echo
echo "WireGuard exit node installed."
echo "Server public IP detected: $PUBLIC_IP"
echo "Endpoint: $ENDPOINT:51820/UDP"
echo "Server public key: $SERVER_PUBLIC"
echo "Client config (contains a private key): /root/leyer-vpn-client.conf"
echo "Public registry entry (NO private keys): /root/leyer-vpn-registry-entry.json"
echo "Check: wg show wg0"
echo "IMPORTANT: allow inbound UDP/51820 in your VPS provider firewall."
