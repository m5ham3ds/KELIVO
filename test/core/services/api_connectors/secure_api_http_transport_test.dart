import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:Kelivo/core/services/api_connectors/secure_api_http_transport.dart';

void main() {
  group('SecureApiHttpTransport SSRF policy', () {
    test('rejects mixed public/private DNS answers before opening a socket', () async {
      var socketCalls = 0;
      final transport = SecureApiHttpTransport(
        dnsResolver: (_) async => [
          InternetAddress('8.8.8.8'),
          InternetAddress('10.0.0.12'),
        ],
        socketConnector: (_, __) async {
          socketCalls++;
          throw const SocketException('unexpected connector call');
        },
      );
      final client = transport.createClient();
      addTearDown(client.close);

      await expectLater(
        client.get(Uri.https('api.example.test', '/')),
        throwsA(anything),
      );
      expect(socketCalls, 0);
    });

    test('pins the connection to the exact public IP returned by checked DNS', () async {
      var lookupCalls = 0;
      InternetAddress? connectedAddress;
      final checkedAddress = InternetAddress('8.8.8.8');
      final transport = SecureApiHttpTransport(
        dnsResolver: (host) async {
          lookupCalls++;
          expect(host, 'api.example.test');
          return [checkedAddress];
        },
        socketConnector: (address, port) async {
          connectedAddress = address;
          expect(port, 443);
          throw const SocketException('stop after observing pinned address');
        },
      );
      final client = transport.createClient();
      addTearDown(client.close);

      await expectLater(
        client.get(Uri.https('api.example.test', '/')),
        throwsA(anything),
      );
      expect(lookupCalls, 1);
      expect(connectedAddress?.address, checkedAddress.address);
    });

    test('rejects non-HTTPS destinations before DNS resolution', () async {
      var lookupCalls = 0;
      final transport = SecureApiHttpTransport(
        dnsResolver: (_) async {
          lookupCalls++;
          return [InternetAddress('8.8.8.8')];
        },
        socketConnector: (_, __) async =>
            throw const SocketException('unexpected connector call'),
      );
      final client = transport.createClient();
      addTearDown(client.close);

      await expectLater(
        client.get(Uri.http('api.example.test', '/')),
        throwsA(anything),
      );
      expect(lookupCalls, 0);
    });

    test('rejects private, loopback, link-local, documentation and special ranges', () {
      for (final raw in [
        '0.0.0.0',
        '10.0.0.1',
        '100.64.0.1',
        '127.0.0.1',
        '169.254.1.1',
        '172.16.0.1',
        '192.0.0.1',
        '192.31.196.1',
        '192.52.193.1',
        '192.168.1.1',
        '192.175.48.1',
        '198.18.0.1',
        '203.0.113.1',
        '255.255.255.255',
        '::',
        '::1',
        'fc00::1',
        'fe80::1',
        '2001:db8::1',
        '2002::1',
      ]) {
        expect(
          SecureApiHttpTransport.isPublicAddress(InternetAddress(raw)),
          isFalse,
          reason: raw,
        );
      }
      for (final raw in ['8.8.8.8', '1.1.1.1', '2001:4860:4860::8888']) {
        expect(
          SecureApiHttpTransport.isPublicAddress(InternetAddress(raw)),
          isTrue,
          reason: raw,
        );
      }
    });
  });
}
