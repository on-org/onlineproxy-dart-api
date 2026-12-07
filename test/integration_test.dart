// Opt-in integration test against a LOCAL backend, read-only calls only.
// Skipped unless both are set:
//   ONLINEPROXY_IT_BASE=http://onlinesim-mobile-proxy-reseller.test/api/
//   ONLINEPROXY_IT_KEY=<token>
// A non-local host is refused.
@TestOn('vm')
library;

import 'dart:io';

import 'package:http/io_client.dart';
import 'package:onlineproxy/onlineproxy.dart';
import 'package:test/test.dart';

final _env = Platform.environment;
final _base = _env['ONLINEPROXY_IT_BASE'] ?? '';
final _key = _env['ONLINEPROXY_IT_KEY'] ?? '';
final _enabled = _base.isNotEmpty && _key.isNotEmpty;

bool _isLocal(String host) =>
    host == 'localhost' ||
    host == '127.0.0.1' ||
    host.endsWith('.test') ||
    host.endsWith('.localhost');

/// Test-only transport: local backends use a self-signed certificate. Not
/// part of the SDK API.
HttpTransport _insecureTransport() => HttpTransport(IOClient(
      HttpClient()..badCertificateCallback = (cert, host, port) => true,
    ));

final _money = RegExp(r'^-?\d+\.\d{2}$');

void main() {
  if (_enabled && !_isLocal(Uri.parse(_base).host)) {
    throw StateError(
        'refusing non-local integration host ${Uri.parse(_base).host}');
  }
  final transport = _insecureTransport();
  final client =
      OnlineProxy(apiKey: _key, baseUrl: _base, transport: transport);
  tearDownAll(transport.close);

  group('integration: read-only', () {
    test('client.balance', () async {
      expect((await client.client.balance()).balance, matches(_money));
    });

    test('client.filters', () async {
      expect((await client.client.filters()).geoCountry, isA<List<String?>>());
    });

    test('client.tariffs', () async {
      for (final t in await client.client.tariffs()) {
        expect(t.price, matches(_money));
      }
    });

    test('client.proxies', () async {
      expect(await client.client.proxies(), isA<List<Proxy>>());
    });

    test('orders.list', () async {
      expect((await client.orders.list()).meta.perPage, 15);
    });

    test('account.payment, periods, fee', () async {
      expect(await client.account.payment(), isA<Balances>());
      expect(await client.account.periods(), isA<List<int>>());
      expect((await client.account.fee()).min, matches(_money));
    });

    test('sale.catalog and sale.countries (no token)', () async {
      final anon = OnlineProxy(baseUrl: _base, transport: transport);
      expect(await anon.sale.catalog(), isA<List<CatalogItem>>());
      expect(await anon.sale.countries(), isA<List<String>>());
    });

    test('a wrong token → AuthException', () async {
      final bad =
          OnlineProxy(apiKey: '0|wrong', baseUrl: _base, transport: transport);
      await expectLater(bad.client.balance(), throwsA(isA<AuthException>()));
    });
  },
      skip: _enabled ? false : 'set ONLINEPROXY_IT_BASE and ONLINEPROXY_IT_KEY',
      timeout: const Timeout(Duration(seconds: 30)));
}
