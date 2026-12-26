import 'dart:convert';
import 'dart:io';

/// Public metadata for a WireGuard exit node. Never contains client secrets.
class WireGuardServer {
  const WireGuardServer({
    required this.id,
    required this.country,
    required this.city,
    required this.name,
    required this.endpoint,
    required this.port,
    required this.publicKey,
    required this.addresses,
    required this.dns,
    required this.enabled,
    this.mtu,
    this.supportsIpv4 = true,
    this.supportsIpv6 = false,
  });

  final String id, country, city, name, endpoint, publicKey;
  final int port;
  final List<String> addresses, dns;
  final bool enabled, supportsIpv4, supportsIpv6;
  final int? mtu;

  factory WireGuardServer.fromJson(Map<String, dynamic> json) {
    String stringValue(String key) {
      final value = json[key];
      if (value is! String || value.trim().isEmpty) {
        throw FormatException('Invalid server field: $key');
      }
      return value.trim();
    }

    final id = stringValue('id');
    final country = stringValue('country');
    final endpoint = stringValue('endpoint');
    final publicKey = stringValue('public_key');
    final port = json['port'];
    final addresses = json['addresses'];
    final dns = json['dns'];
    final enabled = json['enabled'];

    if (!RegExp(r'^[a-z0-9][a-z0-9-]{2,63}$').hasMatch(id)) {
      throw const FormatException('Invalid server id');
    }
    if (!RegExp(r'^[A-Z]{2}$').hasMatch(country)) {
      throw const FormatException('Invalid country code');
    }
    if (port is! int || port < 1 || port > 65535) {
      throw const FormatException('Invalid WireGuard UDP port');
    }
    if (!RegExp(r'^[A-Za-z0-9+/]{43}=$').hasMatch(publicKey)) {
      throw const FormatException('Invalid WireGuard public key');
    }
    if (addresses is! List || addresses.isEmpty ||
        addresses.any((value) => value is! String || !_isCidr(value))) {
      throw const FormatException('Invalid tunnel address list');
    }
    if (dns is! List || dns.isEmpty ||
        dns.any((value) => value is! String || InternetAddress.tryParse(value) == null)) {
      throw const FormatException('Invalid DNS address list');
    }
    if (enabled is! bool) {
      throw const FormatException('Invalid enabled flag');
    }

    final mtu = json['mtu'];
    if (mtu != null && (mtu is! int || mtu < 1280 || mtu > 9000)) {
      throw const FormatException('Invalid MTU');
    }

    return WireGuardServer(
      id: id,
      country: country,
      city: stringValue('city'),
      name: stringValue('name'),
      endpoint: endpoint,
      port: port,
      publicKey: publicKey,
      addresses: List<String>.unmodifiable(addresses.cast<String>()),
      dns: List<String>.unmodifiable(dns.cast<String>()),
      enabled: enabled,
      mtu: mtu as int?,
      supportsIpv4: json['supports_ipv4'] as bool? ?? true,
      supportsIpv6: json['supports_ipv6'] as bool? ?? false,
    );
  }

  static bool _isCidr(String value) {
    final parts = value.split('/');
    if (parts.length != 2) return false;
    final address = InternetAddress.tryParse(parts.first);
    final prefix = int.tryParse(parts.last);
    if (address == null || prefix == null) return false;
    final maxPrefix = address.type == InternetAddressType.IPv4 ? 32 : 128;
    return prefix >= 0 && prefix <= maxPrefix;
  }

  Map<String, Object?> toJson() => {
        'id': id, 'country': country, 'city': city, 'name': name,
        'endpoint': endpoint, 'port': port, 'public_key': publicKey,
        'addresses': addresses, 'dns': dns, 'enabled': enabled,
        if (mtu != null) 'mtu': mtu,
        'supports_ipv4': supportsIpv4, 'supports_ipv6': supportsIpv6,
      };
}

class WireGuardServerRegistry {
  const WireGuardServerRegistry({
    required this.schemaVersion,
    required this.servers,
    this.generatedAt,
  });

  final int schemaVersion;
  final DateTime? generatedAt;
  final List<WireGuardServer> servers;

  factory WireGuardServerRegistry.decode(String source) {
    final decoded = jsonDecode(source);
    if (decoded is! Map<String, dynamic> ||
        decoded['schema_version'] != 1 ||
        decoded['servers'] is! List) {
      throw const FormatException('Invalid LEYER VPN server registry');
    }
    final generated = decoded['generated_at'];
    final generatedAt = generated == null ? null : DateTime.tryParse(generated as String);
    if (generated != null && generatedAt == null) {
      throw const FormatException('Invalid registry timestamp');
    }
    final servers = (decoded['servers'] as List).map((item) {
      if (item is! Map<String, dynamic>) {
        throw const FormatException('Invalid server record');
      }
      return WireGuardServer.fromJson(item);
    }).toList(growable: false);
    if (servers.map((server) => server.id).toSet().length != servers.length) {
      throw const FormatException('Duplicate server id');
    }
    return WireGuardServerRegistry(
      schemaVersion: 1,
      generatedAt: generatedAt,
      servers: List<WireGuardServer>.unmodifiable(servers),
    );
  }

  List<WireGuardServer> get availableServers =>
      servers.where((server) => server.enabled).toList(growable: false);
}
