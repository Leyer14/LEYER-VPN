import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:lxbox/models/wireguard_server.dart';

void main() {
  const publicKey = 'AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA=';
  Map<String, Object?> validServer({String id = 'de-frankfurt-01'}) => {
        'id': id, 'country': 'DE', 'city': 'Frankfurt',
        'name': 'Germany 01', 'endpoint': 'vpn.example.net',
        'port': 51820, 'public_key': publicKey,
        'addresses': ['10.77.0.2/32', 'fd77::2/128'],
        'dns': ['1.1.1.1'], 'enabled': true,
        'supports_ipv4': true, 'supports_ipv6': true,
      };

  String registry(List<Map<String, Object?>> servers) => jsonEncode({
        'schema_version': 1, 'generated_at': null, 'servers': servers,
      });

  test('decodes an empty registry without inventing servers', () {
    final value = WireGuardServerRegistry.decode(registry([]));
    expect(value.servers, isEmpty);
    expect(value.availableServers, isEmpty);
  });

  test('decodes and filters server metadata', () {
    final value = WireGuardServerRegistry.decode(registry([validServer()]));
    expect(value.servers.single.country, 'DE');
    expect(value.availableServers, hasLength(1));
    expect(value.servers.single.addresses, contains('fd77::2/128'));
  });

  test('rejects malformed WireGuard public keys', () {
    final server = validServer()..['public_key'] = 'not-a-key';
    expect(() => WireGuardServer.fromJson(server), throwsFormatException);
  });

  test('rejects duplicate ids', () {
    expect(
      () => WireGuardServerRegistry.decode(
        registry([validServer(), validServer()]),
      ),
      throwsFormatException,
    );
  });

  test('does not serialize private key fields', () {
    final server = WireGuardServer.fromJson(validServer());
    expect(server.toJson().keys, isNot(contains('private_key')));
  });
}
