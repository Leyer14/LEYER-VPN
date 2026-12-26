#!/usr/bin/env python3
"""Dependency-free safety checks for the public server registry."""
import json
import re
import sys
from pathlib import Path

REGISTRY = Path(__file__).resolve().parents[1] / "servers" / "registry.json"
SECRET_KEYS = {"private_key", "preshared_key", "client_private_key", "peer_private_key", "password", "token"}


def walk(value, path="$"):
    if isinstance(value, dict):
        for key, child in value.items():
            if key.lower() in SECRET_KEYS:
                raise ValueError(f"secret field is forbidden in public registry: {path}.{key}")
            yield from walk(child, f"{path}.{key}")
    elif isinstance(value, list):
        for index, child in enumerate(value):
            yield from walk(child, f"{path}[{index}]")


def main():
    data = json.loads(REGISTRY.read_text(encoding="utf-8"))
    if data.get("schema_version") != 1 or not isinstance(data.get("servers"), list):
        raise ValueError("invalid registry envelope")
    ids = set()
    for server in data["servers"]:
        required = ("id", "country", "city", "name", "endpoint", "port", "public_key", "addresses", "dns", "enabled")
        missing = [key for key in required if key not in server]
        if missing:
            raise ValueError(f"server missing fields: {', '.join(missing)}")
        if server["id"] in ids:
            raise ValueError(f"duplicate server id: {server['id']}")
        ids.add(server["id"])
        if not re.fullmatch(r"[A-Z]{2}", server["country"]):
            raise ValueError(f"invalid ISO country code: {server['id']}")
        if not 1 <= int(server["port"]) <= 65535:
            raise ValueError(f"invalid UDP port: {server['id']}")
        if not re.fullmatch(r"[A-Za-z0-9+/]{43}=", server["public_key"]):
            raise ValueError(f"invalid WireGuard public key encoding: {server['id']}")
        if not isinstance(server["addresses"], list) or not server["addresses"]:
            raise ValueError(f"addresses must be a non-empty list: {server['id']}")
        if not isinstance(server["dns"], list) or not server["dns"]:
            raise ValueError(f"DNS must be a non-empty list: {server['id']}")
    list(walk(data))
    print(f"Registry valid: {len(data['servers'])} server(s).")


if __name__ == "__main__":
    try:
        main()
    except Exception as exc:
        print(f"Registry validation failed: {exc}", file=sys.stderr)
        raise SystemExit(1)
