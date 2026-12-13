import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:http/io_client.dart';

typedef ApiConnectorDnsResolver =
    Future<List<InternetAddress>> Function(String host);
typedef ApiConnectorSocketConnector =
    Future<ConnectionTask<Socket>> Function(
      InternetAddress address,
      int port,
    );

/// Creates an HTTPS-only client that pins each newly opened socket to an IP
/// address returned by the same DNS lookup that was checked for SSRF.
///
/// Redirects are disabled by the runtime. Each execution gets a fresh client,
/// so a connection reused from an earlier DNS result cannot outlive the
/// per-request address policy.
final class SecureApiHttpTransport {
  SecureApiHttpTransport({
    ApiConnectorDnsResolver? dnsResolver,
    ApiConnectorSocketConnector? socketConnector,
    this.dnsTimeout = const Duration(seconds: 10),
    this.connectTimeout = const Duration(seconds: 15),
  }) : _dnsResolver = dnsResolver ?? _lookup,
       _socketConnector = socketConnector ?? _connect;

  final ApiConnectorDnsResolver _dnsResolver;
  final ApiConnectorSocketConnector _socketConnector;
  final Duration dnsTimeout;
  final Duration connectTimeout;

  http.Client createClient() {
    final client = HttpClient()
      ..findProxy = (_) => 'DIRECT'
      ..connectionTimeout = connectTimeout
      ..maxConnectionsPerHost = 2
      ..connectionFactory = (uri, proxyHost, proxyPort) async {
        if (proxyHost != null || proxyPort != null) {
          throw const SocketException(
            'api_connector_proxy_not_allowed',
          );
        }
        _validateUri(uri);
        final List<InternetAddress> addresses;
        try {
          addresses = await _dnsResolver(uri.host).timeout(dnsTimeout);
        } on Object {
          throw const SocketException(
            'api_connector_dns_resolution_failed',
          );
        }
        if (addresses.isEmpty ||
            addresses.any((address) => !isPublicAddress(address))) {
          throw const SocketException(
            'api_connector_destination_not_public',
          );
        }

        // Socket.startConnect receives an InternetAddress, not the hostname;
        // the HttpClient retains the URL hostname for TLS SNI/certificate
        // validation while the TCP socket is pinned to the checked IP.
        return _socketConnector(addresses.first, uri.port);
      };

    return IOClient(client);
  }

  static Future<List<InternetAddress>> _lookup(String host) =>
      InternetAddress.lookup(host);

  static Future<ConnectionTask<Socket>> _connect(
    InternetAddress address,
    int port,
  ) => Socket.startConnect(address, port);

  static void _validateUri(Uri uri) {
    if (uri.scheme.toLowerCase() != 'https' ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty ||
        uri.port != 443 ||
        uri.hasFragment ||
        !_isPublicHostname(uri.host)) {
      throw const SocketException(
        'api_connector_destination_not_allowed',
      );
    }
  }

  static bool _isPublicHostname(String host) {
    final value = host.toLowerCase();
    if (value.length > 253 ||
        value.endsWith('.') ||
        value == 'localhost' ||
        value.endsWith('.localhost') ||
        value.endsWith('.local') ||
        InternetAddress.tryParse(value) != null) {
      return false;
    }
    return RegExp(
      r'^(?=.{1,253}$)(?:[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?\.)+[a-z]{2,63}$',
    ).hasMatch(value);
  }

  /// Rejects special-use, private, loopback, link-local, documentation,
  /// benchmarking, multicast, transition and unspecified address ranges.
  static bool isPublicAddress(InternetAddress address) {
    final bytes = address.rawAddress;
    if (address.type == InternetAddressType.IPv4 && bytes.length == 4) {
      final a = bytes[0];
      final b = bytes[1];
      final c = bytes[2];
      final d = bytes[3];
      if (a == 0 ||
          a == 10 ||
          a == 127 ||
          a >= 224 ||
          (a == 100 && b >= 64 && b <= 127) ||
          (a == 169 && b == 254) ||
          (a == 172 && b >= 16 && b <= 31) ||
          (a == 192 && b == 0) ||
          (a == 192 && b == 31 && c == 196) ||
          (a == 192 && b == 52 && c == 193) ||
          (a == 192 && b == 88 && c == 99) ||
          (a == 192 && b == 168) ||
          (a == 192 && b == 175 && c == 48) ||
          (a == 198 &&
              (b == 18 ||
                  b == 19 ||
                  (b == 51 && c == 100))) ||
          (a == 203 && b == 0 && c == 113) ||
          (a == 255 && b == 255 && c == 255 && d == 255)) {
        return false;
      }
      return true;
    }

    if (address.type == InternetAddressType.IPv6 && bytes.length == 16) {
      final first = bytes[0];
      final second = bytes[1];
      final third = bytes[2];
      final fourth = bytes[3];
      if ((first & 0xe0) != 0x20) return false;
      final thirdAndFourth = (third << 8) | fourth;
      if (first == 0x20 &&
          second == 0x01 &&
          (thirdAndFourth <= 0x01ff ||
              (third == 0x0d && fourth == 0xb8))) {
        return false;
      }
      if (first == 0x20 && second == 0x02) return false;
      if (first == 0x3f && (second & 0xf0) == 0xf0) return false;
      return true;
    }
    return false;
  }
}
