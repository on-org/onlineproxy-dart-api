// MockOnlineProxy through the real client: every operation, every control
// helper, errors and cooldowns.
import 'dart:convert';

import 'package:onlineproxy/onlineproxy.dart';
import 'package:test/test.dart';

const _de = OrderFilter(geoCountry: ['DE']);
const _us = OrderFilter(geoCountry: ['US']);

/// A mock with one DE private proxy bought for a day.
Future<(MockOnlineProxy, OnlineProxy, Proxy)> _withProxy([
  MockOnlineProxy? given,
]) async {
  final mock = given ?? MockOnlineProxy();
  final client = mock.client();
  final proxy =
      await client.client.order(filters: _de, period: 1, price: '2.50');
  return (mock, client, proxy);
}

/// A raw request to the mock: (HTTP status, decoded body).
Future<(int, Object?)> _raw(
  MockOnlineProxy mock,
  String pathAndQuery, {
  String method = 'GET',
  Object? body,
  String? key = 'mock-key',
}) async {
  final res = await mock.send(TransportRequest(
    method: method,
    url: Uri.parse('https://x.test/api/$pathAndQuery'),
    headers: {if (key != null) 'Authorization': 'Bearer $key'},
    body: body == null ? null : jsonEncode(body),
  ));
  return (
    res.status,
    res.text.startsWith('<') ? res.text : jsonDecode(res.text)
  );
}

Matcher _api<T extends ApiException>(int status, [String? message]) {
  var m = isA<T>().having((e) => e.status, 'status', status);
  if (message != null) m = m.having((e) => e.message, 'message', message);
  return throwsA(m);
}

void main() {
  group('auth and transport', () {
    test('a missing or wrong token is 401 Unauthenticated.', () async {
      final mock = MockOnlineProxy();
      for (final key in ['nope', '']) {
        await expectLater(mock.client(apiKey: key).client.balance(),
            _api<AuthException>(401, 'Unauthenticated.'));
      }
    });

    test('rotate, catalog and countries need no token', () async {
      final anon = MockOnlineProxy().client(apiKey: '');
      expect(await anon.sale.catalog(), hasLength(2));
      expect(await anon.sale.countries(), ['DE', 'US']);
      await expectLater(anon.client.rotate('t' * 64), _api<ApiException>(400));
      await expectLater(anon.sale.pools(), throwsA(isA<AuthException>()));
    });

    test('works as the transport of a client built by hand; logs requests',
        () async {
      final mock = MockOnlineProxy(apiKey: 'k', balance: '5.00');
      final client =
          OnlineProxy(apiKey: 'k', lang: 'de', transport: mock.transport);
      expect((await client.client.balance()).balance, '5.00');
      await client.client.tariffs(const ProxyFilter(geoCountry: ['DE']));
      final [first, second] = mock.requests;
      expect([
        first.method,
        first.path,
        first.query,
        first.body
      ], [
        'GET',
        'client/v1/balance',
        {'lang': 'de'},
        null
      ]);
      expect(first.headers['authorization'], 'Bearer k');
      expect(first.headers['accept'], 'application/json');
      expect(second.path, 'client/v1/tariffs');
      expect(second.query, {
        'geo_country[]': ['DE'],
        'lang': 'de',
      });
    });

    test('an unknown route is a non-JSON 404; a wrong method 405', () async {
      final mock = MockOnlineProxy();
      expect((await _raw(mock, 'nope')).$1, 404);
      expect((await _raw(mock, 'client/v1/balance', method: 'POST')).$1, 405);
      await expectLater(
          mock.client().orders.recovery(1), throwsA(isA<NotFoundException>()));
    });
  });

  group('client API', () {
    test(
        'filters: values of offers in stock; geo_country with > 2 countries '
        'comes as an object and is normalized', () async {
      final mock = MockOnlineProxy();
      final client = mock.client();
      final filters = await client.client.filters();
      expect(filters.geoCountry, ['DE', 'US']);
      expect(filters.geoRegion, ['Land Berlin', 'New York']);
      expect(
          [for (final c in filters.geoCity) c.geoCity], ['Berlin', 'New York']);
      expect([for (final o in filters.geoOperator) o.geoOperator],
          ['Vodafone', 'Verizon']);
      expect(filters.type, ['private', 'shared']);
      expect(filters.protocol, ['http', 'socks5']);

      mock.addOffer(const MockOffer(
        country: 'GB',
        type: ProxyType.shared,
        operator: 'EE',
        city: 'London',
        protocol: [Protocol.http],
        prices: {1: '1.00'},
        stock: 1,
      ));
      final (_, raw) = await _raw(mock, 'client/v1/filters');
      expect((raw! as Map)['geo_country'], {'0': 'DE', '2': 'US', '4': 'GB'});
      expect((await client.client.filters()).geoCountry, ['DE', 'US', 'GB']);
      expect(
        (await client.client.filters(const ProxyFilter(
          type: [ProxyType.shared],
          protocol: [Protocol.socks5],
        )))
            .geoCountry,
        ['US'],
      );
      mock.setStock('US', ProxyType.shared, 0);
      expect(
        (await client.client
                .filters(const ProxyFilter(type: [ProxyType.shared])))
            .geoCountry,
        ['GB'],
      );
    });

    test('tariffs: minimum price per period among matching offers', () async {
      final client = MockOnlineProxy().client();
      String show(List<Tariff> ts) =>
          [for (final t in ts) '${t.period}=${t.price}'].join(' ');
      expect(show(await client.client.tariffs()), '1=0.90 7=5.00 30=18.00');
      expect(show(await client.client.tariffs(_de)), '1=2.50 7=12.00 30=40.00');
      expect(await client.client.tariffs(const ProxyFilter(geoCountry: ['FR'])),
          isEmpty);
    });

    test('order: 201 Proxy, stock −1, balance −price; deterministic token',
        () async {
      final (mock, client, proxy) = await _withProxy();
      expect([
        proxy.id,
        proxy.login,
        proxy.password,
        proxy.protocol,
        proxy.host,
        proxy.port,
        proxy.geoCountry,
        proxy.geoCity,
        proxy.geoOperator,
        proxy.private,
        proxy.rotateIpFreq,
        proxy.rotateIpFreqOptions,
        proxy.cityRotation,
        proxy.rotateCityFreq,
        proxy.startAt,
        proxy.stopAt,
      ], [
        1,
        'user1',
        'pass1',
        'http',
        'proxy1.mock.invalid',
        10001,
        'DE',
        'Berlin',
        'Vodafone',
        true,
        0,
        null,
        true,
        0,
        '2026-01-01T00:00:00.000000Z',
        '2026-01-02T00:00:00.000000Z',
      ]);
      expect(proxy.rotateIpUrl,
          'https://onlineproxy.io/api/client/v1/rotate?token=t${'1'.padLeft(63, '0')}');
      expect(mock.balance(), '97.50');
      expect((await client.client.balance()).balance, '97.50');
      expect(mock.orders(), hasLength(1));
      final socks = await client.client.order(
        filters:
            const OrderFilter(geoCountry: ['US'], protocol: [Protocol.socks5]),
        period: 7,
        price: '5.00',
      );
      expect([socks.protocol, socks.private, socks.cityRotation],
          ['socks5', false, false]);
    });

    test(
        'order: 422 for missing/invalid period and price, 400 for a wrong '
        'price, no stock or low balance', () async {
      final mock = MockOnlineProxy(balance: '1.00');
      final client = mock.client();
      await expectLater(
        client.client.order(period: 0, price: '1'),
        throwsA(isA<ValidationException>().having((e) => e.errors, 'errors', {
          'period': ['The selected period is invalid.'],
        })),
      );
      final (status, missing) = await _raw(mock, 'client/v1/order',
          method: 'POST', body: <String, Object>{});
      expect(status, 422);
      expect((missing! as Map)['message'],
          'The period field is required. (and 1 more error)');
      expect(((missing as Map)['errors'] as Map).keys, ['period', 'price']);
      await expectLater(
          client.client.order(filters: _de, period: 1, price: '2.40'),
          _api<ApiException>(400, 'No proxies available to order'));
      await expectLater(
          client.client.order(filters: _de, period: 1, price: '2.50'),
          _api<ApiException>(400, 'Low Balance'));
      mock
        ..setBalance('100.00')
        ..setStock('DE', ProxyType.private, 0);
      await expectLater(
          client.client.order(filters: _de, period: 1, price: '2.50'),
          _api<ApiException>(400));
    });

    test('proxies, proxy, expire, advanceClock: active vs finished', () async {
      final (mock, client, proxy) = await _withProxy();
      List<int> ids(List<Proxy> ps) => [for (final p in ps) p.id];
      expect(ids(await client.client.proxies()), [proxy.id]);
      expect(await client.client.proxies(expired: true), isEmpty);
      mock.advanceClock(86400);
      expect(await client.client.proxies(), isEmpty);
      expect(ids(await client.client.proxies(expired: true)), [proxy.id]);
      expect((await client.client.proxy(proxy.id)).id, proxy.id);
      await expectLater(client.client.proxy(99),
          _api<NotFoundException>(404, 'Order not found.'));

      final second =
          await client.client.order(filters: _de, period: 1, price: '2.50');
      mock.expire(second.id);
      expect(await client.client.proxies(), isEmpty);
      expect(() => mock.expire(99), throwsStateError);
    });

    test(
        'updateProxy: values change; 422 above 60 or an unsupported city '
        'rotation; 400 when expired', () async {
      final (mock, client, proxy) = await _withProxy();
      final updated = await client.client
          .updateProxy(proxy.id, rotateIpFreq: 5, rotateCityFreq: 2);
      expect([updated.rotateIpFreq, updated.rotateCityFreq], [5, 2]);
      await expectLater(
        client.client.updateProxy(proxy.id, rotateIpFreq: 61),
        throwsA(isA<ValidationException>().having((e) => e.errors, 'errors', {
          'rotate_ip_freq': ['The rotate ip freq must not be greater than 60.'],
        })),
      );
      final shared =
          await client.client.order(filters: _us, period: 1, price: '0.90');
      await expectLater(client.client.updateProxy(shared.id, rotateCityFreq: 8),
          throwsA(isA<ValidationException>()));
      mock.expire(proxy.id);
      await expectLater(client.client.updateProxy(proxy.id, rotateIpFreq: 0),
          _api<ApiException>(400, 'Proxy expired.'));
    });

    test('rotateCity: 202, again within 180 s → 429 with retryAfter', () async {
      final (mock, client, proxy) = await _withProxy();
      expect(await client.client.rotateCity(proxy.id), isTrue);
      mock.advanceClock(30);
      await expectLater(
        client.client.rotateCity(proxy.id),
        throwsA(isA<RateLimitException>()
            .having((e) => e.retryAfter, 'retryAfter', 150)
            .having((e) => e.message, 'message',
                'Too many attempts. Try again in 150 seconds.')),
      );
      mock.advanceClock(150);
      expect(await client.client.rotateCity(proxy.id), isTrue);
      final shared =
          await client.client.order(filters: _us, period: 1, price: '0.90');
      await expectLater(
          client.client.rotateCity(shared.id), _api<ApiException>(400));
    });

    test('fingerprint: profiles, set, reset with null, 422 unknown, 400 shared',
        () async {
      final (_, client, proxy) = await _withProxy();
      final profiles = await client.client.fingerprintProfiles(proxy.id);
      expect(profiles.current, isNull);
      expect(profiles.profiles, contains('Linux'));
      expect(await client.client.setFingerprint(proxy.id, 'Linux'), isTrue);
      expect(
          (await client.client.fingerprintProfiles(proxy.id)).current, 'Linux');
      await expectLater(
        client.client.setFingerprint(proxy.id, 'BeOS'),
        throwsA(isA<ValidationException>().having((e) => e.errors, 'errors', {
          'fingerprint': ['Invalid fingerprint value.'],
        })),
      );
      expect(await client.client.setFingerprint(proxy.id, null), isTrue);
      expect(
          (await client.client.fingerprintProfiles(proxy.id)).current, isNull);
      final shared =
          await client.client.order(filters: _us, period: 1, price: '0.90');
      await expectLater(client.client.fingerprintProfiles(shared.id),
          _api<ApiException>(400, "Provider doesn't support fingerprint."));
      await expectLater(client.client.setFingerprint(shared.id, null),
          _api<ApiException>(400));
      await expectLater(client.client.setFingerprint(shared.id, 'Linux'),
          _api<ValidationException>(422));
    });

    test(
        'rotate by token: 202; 429 within 120 s; 400 unknown or expired; '
        '422 missing', () async {
      final (mock, client, proxy) = await _withProxy();
      final url = proxy.rotateIpUrl!;
      expect(await client.client.rotate(url), isTrue);
      expect(mock.requests.last.headers.containsKey('authorization'), isFalse);
      mock.advanceClock(119);
      await expectLater(
        client.client.rotate(url),
        throwsA(isA<RateLimitException>()
            .having((e) => e.retryAfter, 'retryAfter', 1)
            .having((e) => e.message, 'message',
                'Too many attempts. Try again in 1 seconds.')),
      );
      mock.advanceClock(1);
      expect(await client.client.rotate(url), isTrue);
      await expectLater(client.client.rotate('u' * 64),
          _api<ApiException>(400, "Proxy expired or doesn't exist."));
      await expectLater(
        client.client.rotate(''),
        throwsA(isA<ValidationException>().having((e) => e.errors, 'errors', {
          'token': ['The token field is required.'],
        })),
      );
      mock
        ..expire(proxy.id)
        ..advanceClock(200);
      await expectLater(client.client.rotate(url), _api<ApiException>(400));
    });
  });

  group('sale', () {
    test('catalog: shared then private, periods 1/7/30, null when out of stock',
        () async {
      final [de, us] = await MockOnlineProxy().client().sale.catalog();
      String show(List<CatalogTypePrice> ts) =>
          [for (final t in ts) '${t.type}=${t.price}'].join(' ');
      expect(de.country, 'DE');
      expect(show(de.types), 'shared=null private=2.50');
      expect([
        for (final p in de.periods) '${p.period}: ${show(p.types)}'
      ], [
        '1: shared=null private=2.50',
        '7: shared=null private=12.00',
        '30: shared=null private=40.00',
      ]);
      expect(show(us.types), 'shared=0.90 private=null');
    });

    test('pools: one item per period, country, type and price with the stock',
        () async {
      final client = MockOnlineProxy().client();
      final [pool] = await client.sale
          .pools(filter: const ProxyFilter(geoCountry: ['DE']), period: 7);
      expect([
        pool.filters.geoCountry,
        pool.filters.type,
        pool.count,
        pool.price,
        pool.period
      ], [
        'DE',
        'private',
        5,
        '12.00',
        7
      ]);
      expect(await client.sale.pools(), hasLength(6));
      expect(await client.sale.pools(cityRotation: true), hasLength(3));
    });

    test('offer: characteristics; 400 when the stock is short; 422 bad count',
        () async {
      final client = MockOnlineProxy().client();
      const filters = OfferFilter(type: ProxyType.private);
      final offer = await client.sale
          .offer(filters: filters, period: 1, price: '2.50', count: 5);
      expect([
        offer.geoCity,
        offer.geoOperator,
        offer.network,
        offer.vpn,
        offer.fingerprintSupported
      ], [
        ['Berlin'],
        ['Vodafone'],
        ['4g'],
        false,
        true
      ]);
      expect([offer.rotate?.configurable, offer.rotate?.freq], [true, null]);
      await expectLater(
          client.sale
              .offer(filters: filters, period: 1, price: '2.50', count: 6),
          _api<ApiException>(400));
      await expectLater(
        client.sale
            .offer(filters: filters, period: 1, price: '2.50', count: 11),
        throwsA(isA<ValidationException>()
            .having((e) => e.errors.keys, 'errors', ['count'])),
      );
    });

    test(
        'orderMany: Order at the pool price; 400 for another price or low '
        'funds; 422 for a showcase proxy', () async {
      final mock = MockOnlineProxy(balance: '3.00');
      final client = mock.client();
      final order =
          await client.sale.orderMany(filters: _de, period: 1, price: '2.50');
      expect([
        order.id,
        order.price,
        order.fee,
        order.income,
        order.ipVersion,
        order.geoRegion,
        order.batchOrderId
      ], [
        1,
        '2.50',
        '0.75',
        '1.75',
        'IPv4',
        'Land Berlin',
        null
      ]);
      expect(mock.balance(), '0.50');
      await expectLater(client.sale.orderMany(period: 1, price: '2.49'),
          _api<ApiException>(400, 'No proxies available to order'));
      await expectLater(client.sale.orderMany(period: 1, price: '2.50'),
          _api<ApiException>(400, 'Insufficient funds.'));
      await expectLater(
        client.sale.orderMany(
            period: 1, price: '2.50', proxyId: 1, referrerShopId: 'x'),
        throwsA(isA<ValidationException>().having((e) => e.errors, 'errors', {
          'proxy_id': ['The proxy_id is invalid.'],
        })),
      );
    });

    test('batchOrder: all or nothing; created orders carry batch_order_id',
        () async {
      final mock = MockOnlineProxy();
      final client = mock.client();
      final batch = await client.sale
          .batchOrder(filters: _us, period: 1, price: '0.90', count: 3);
      expect([batch.id, batch.count, batch.status, batch.price],
          [1, 3, 'new', '0.90']);
      expect([
        batch.filters.geoCountry,
        batch.filters.type,
        batch.filters.cityRotation
      ], [
        ['US'],
        <String>[],
        false
      ]);
      expect([for (final o in mock.orders()) o.batchOrderId], [1, 1, 1]);
      expect(mock.balance(), '97.30');
      await expectLater(
          client.sale.batchOrder(period: 1, price: '0.90', count: 3),
          _api<ApiException>(400));
      expect(mock.orders(), hasLength(3));
      final page = await client.orders.list();
      expect([for (final o in page.data) o.batchOrderId], [1, 1, 1]);
    });

    test('subscribe: 201, an identical one 200, 400 while in stock, 429 at 25',
        () async {
      final mock = MockOnlineProxy();
      final client = mock.client();
      await expectLater(
          client.sale.subscribe(filters: _de, email: 'me@example.com'),
          _api<ApiException>(400, 'Proxy in stock'));
      mock.setStock('DE', ProxyType.private, 0);
      final sub = await client.sale
          .subscribe(filters: _de, period: 7, email: 'me@example.com');
      expect([
        sub.email,
        sub.period,
        sub.satisfiedAt,
        sub.filters.geoCountry
      ], [
        'me@example.com',
        7,
        null,
        ['DE']
      ]);
      final (status, _) = await _raw(mock, 'v1/sale/order/subscriptions',
          method: 'POST',
          body: {
            'filters': {
              'geo_country': ['DE'],
            },
            'period': 7,
            'email': 'me@example.com',
          });
      expect(status, 200);
      for (var i = 1; i < 25; i++) {
        await client.sale.subscribe(filters: _de, email: 'u$i@example.com');
      }
      await expectLater(
        client.sale.subscribe(filters: _de, email: 'last@example.com'),
        throwsA(isA<RateLimitException>()
            .having((e) => e.retryAfter, 'retryAfter', isNull)),
      );
      await expectLater(client.sale.subscribe(email: 'not-an-email'),
          throwsA(isA<ValidationException>()));
    });

    test('deferred orders: create (no debit), list, filter by status/recent',
        () async {
      final mock = MockOnlineProxy(balance: '0.00');
      final client = mock.client();
      final deferred = await client.sale
          .createDeferredOrder(filters: _de, period: 1, price: '2.50');
      expect([
        deferred.status,
        deferred.price,
        deferred.orderId,
        deferred.filters.geoCountry
      ], [
        'new',
        '2.50',
        null,
        ['DE']
      ]);
      expect(mock.balance(), '0.00');
      expect([for (final d in await client.sale.deferredOrders()) d.id],
          [deferred.id]);
      expect(await client.sale.deferredOrders(status: 'success'), isEmpty);
      mock.advanceClock(31 * 60);
      expect(await client.sale.deferredOrders(recent: true), isEmpty);
      await expectLater(
          client.sale.createDeferredOrder(period: 1, price: '9.99'),
          _api<ApiException>(400));
    });
  });

  group('orders', () {
    test('list: newest first, 15 per page, links and meta; from/to filter',
        () async {
      final mock = MockOnlineProxy(balance: '1000.00', offers: const [
        MockOffer(
          country: 'DE',
          type: ProxyType.private,
          operator: 'O2',
          city: 'Munich',
          protocol: [Protocol.http],
          prices: {1: '1.00'},
          stock: 20,
        ),
      ]);
      final client = mock.client();
      for (var i = 0; i < 16; i++) {
        await client.client.order(period: 1, price: '1.00');
        mock.advanceClock(60);
      }
      final first = await client.orders.list();
      expect(first.data, hasLength(15));
      expect(first.data.first.id, 16);
      final m = first.meta;
      expect([m.currentPage, m.lastPage, m.from, m.to, m.total, m.perPage],
          [1, 2, 1, 15, 16, 15]);
      expect(first.links.next,
          'https://onlineproxy.io/api/v1/orders/buyer?page=2');
      final second = await client.orders.list(page: 2);
      expect([for (final o in second.data) o.id], [1]);
      final empty = await client.orders.list(page: 3);
      expect([empty.meta.from, empty.meta.to], [null, null]);
      final window = await client.orders
          .list(from: '2026-01-01T00:01:00Z', to: '2026-01-01T00:02:00Z');
      expect([for (final o in window.data) o.id], [3, 2]);
      final local = await client.orders.list(from: '2026-01-01 03:15:00');
      expect(local.data.last.id, 16);
      expect(local.data, hasLength(1));
      await expectLater(client.orders.list(from: 'nope'),
          throwsA(isA<ValidationException>()));
    });

    test(
        'update: rotation and prolong_period; 422 unavailable period; '
        '400 when expired', () async {
      final (mock, client, proxy) = await _withProxy();
      final order = await client.orders
          .update(proxy.id, rotateIpFreq: 10, prolongPeriod: 7);
      expect([order.rotateIpFreq, order.prolongPeriod], [10, 7]);
      expect(
          (await client.orders.update(proxy.id, prolongOff: true))
              .prolongPeriod,
          isNull);
      await expectLater(
        client.orders.update(proxy.id, prolongPeriod: 14),
        throwsA(isA<ValidationException>().having((e) => e.errors, 'errors', {
          'prolong_period': ['The selected renewal period is not available.'],
        })),
      );
      mock.expire(proxy.id);
      await expectLater(client.orders.update(proxy.id),
          _api<ApiException>(400, 'Proxy expired.'));
    });

    test('rotate: 202 with rotateIpAvailableIn; 429 within 60 s; ip_rotated_at',
        () async {
      final (mock, client, proxy) = await _withProxy();
      expect((await client.orders.rotate(proxy.id)).rotateIpAvailableIn, 60);
      mock.advanceClock(59);
      await expectLater(
        client.orders.rotate(proxy.id),
        throwsA(isA<RateLimitException>()
            .having((e) => e.retryAfter, 'retryAfter', 1)),
      );
      mock.advanceClock(1);
      expect((await client.orders.rotate(proxy.id)).rotateIpAvailableIn, 60);
      final listed = (await client.orders.list()).data.first;
      expect(listed.ipRotatedAt, '2026-01-01T00:01:00.000000Z');
    });

    test('credentials, externalIp and vpnConfig; 400 once expired', () async {
      final (mock, client, proxy) = await _withProxy();
      final c = await client.orders.credentials(proxy.id);
      expect([c.protocol, c.host, c.port, c.login, c.password],
          ['http', 'proxy1.mock.invalid', 10001, 'user1', 'pass1']);
      expect((await client.orders.externalIp(proxy.id)).ip, '192.0.2.1');
      final vpn = await client.orders.vpnConfig(proxy.id);
      expect(vpn.contentType, 'text/plain');
      expect(vpn.filename, 'config.ovpn');
      expect(utf8.decode(vpn.bytes), contains('remote proxy1.mock.invalid'));
      mock.expire(proxy.id);
      for (final call in [
        client.orders.credentials(proxy.id),
        client.orders.externalIp(proxy.id),
        client.orders.vpnConfig(proxy.id),
      ]) {
        await expectLater(
            call, _api<ApiException>(400, 'Order is not on sale'));
      }
      await expectLater(
          client.orders.vpnConfig(99), throwsA(isA<NotFoundException>()));
    });

    test('changeProtocol: 201 with changes; 422 same protocol; 400 after two',
        () async {
      final (_, client, proxy) = await _withProxy();
      final change =
          await client.orders.changeProtocol(proxy.id, Protocol.socks5);
      expect(change.orderId, proxy.id);
      expect([change.changes.protocol?.from, change.changes.protocol?.to],
          ['http', 'socks5']);
      expect(
          [change.changes.port?.from, change.changes.port?.to], [10001, 20001]);
      final c = await client.orders.credentials(proxy.id);
      expect([c.protocol, c.port], ['socks5', 20001]);
      await expectLater(client.orders.changeProtocol(proxy.id, Protocol.socks5),
          throwsA(isA<ValidationException>()));
      await client.orders.changeProtocol(proxy.id, Protocol.http);
      await expectLater(client.orders.changeProtocol(proxy.id, Protocol.socks5),
          _api<ApiException>(400, 'Protocol change is not available.'));
    });

    test('recover and recovery: success at once; 400 shared; 404 unknown',
        () async {
      final (_, client, proxy) = await _withProxy();
      final r = await client.orders.recover(proxy.id, replaceAllowed: true);
      expect([r.orderId, r.replaceAllowed, r.status, r.availableIn],
          [proxy.id, true, 'success', 0]);
      final again = await client.orders.recovery(r.id);
      expect([again.id, again.state, again.reboot, again.postcheck],
          [r.id, 'postcheck', 'success', true]);
      await expectLater(client.orders.recovery(999),
          _api<NotFoundException>(404, 'ProxyRecovery not found.'));
      final shared =
          await client.client.order(filters: _us, period: 1, price: '0.90');
      await expectLater(client.orders.recover(shared.id, replaceAllowed: false),
          _api<ApiException>(400, 'Recovery is not supported.'));
    });

    test('feedback: 201 first, then an update keeps omitted fields; 422 short',
        () async {
      final (mock, client, proxy) = await _withProxy();
      final created = await client.orders.feedback(proxy.id, rating: true);
      expect([created.orderId, created.rating, created.review],
          [proxy.id, true, null]);
      final updated =
          await client.orders.feedback(proxy.id, review: 'Works fine');
      expect([updated.id, updated.rating, updated.review],
          [created.id, true, 'Works fine']);
      final (status, _) = await _raw(mock, 'v1/orders/${proxy.id}/feedback',
          method: 'POST', body: {'rating': false});
      expect(status, 200);
      await expectLater(client.orders.feedback(proxy.id, review: 'no'),
          _api<ValidationException>(422));
    });
  });

  group('account', () {
    test('payment: numbers; checkBalance; periods; fee', () async {
      final (_, client, _) = await _withProxy();
      final balances = await client.account.payment();
      expect(
          [balances.payment?.balance, balances.payment?.spent, balances.bonus],
          [97.5, 2.5, null]);
      final short = await client.account.checkBalance('40.00', 3);
      expect([
        short.enough,
        short.lack,
        short.bonusUsage,
        short.bonusLeft,
        short.bonusCredit,
        short.balanceUsage,
        short.balanceLeft
      ], [
        false,
        '22.50',
        '0.00',
        '0.00',
        '0.00',
        '97.50',
        '0.00'
      ]);
      final ok = await client.account.checkBalance('1.00', 2);
      expect([ok.enough, ok.balanceUsage, ok.balanceLeft],
          [true, '2.00', '95.50']);
      await expectLater(client.account.checkBalance('1.00', 11),
          throwsA(isA<ValidationException>()));
      expect(await client.account.periods(), [1, 7, 14, 30]);
      final fee = await client.account.fee();
      expect([fee.percent, fee.min], [30, '0.30']);
    });
  });

  group('control API', () {
    test(
        'failNext: default bodies, a path filter, 429 Retry-After 60, 456, '
        'billing 200 {"error"}', () async {
      final mock = MockOnlineProxy();
      final client = mock.client();
      mock.failNext(401);
      await expectLater(client.client.balance(),
          _api<AuthException>(401, 'Unauthenticated.'));
      mock.failNext(404);
      await expectLater(
          client.client.balance(), throwsA(isA<NotFoundException>()));
      mock.failNext(422, body: {
        'message': 'Bad.',
        'errors': {
          'period': ['Bad.'],
        },
      });
      await expectLater(
        client.client.balance(),
        throwsA(isA<ValidationException>().having((e) => e.errors, 'errors', {
          'period': ['Bad.'],
        })),
      );
      mock.failNext(429);
      await expectLater(
        client.client.balance(),
        throwsA(isA<RateLimitException>()
            .having((e) => e.retryAfter, 'retryAfter', 60)
            .having((e) => e.message, 'message', 'Too Many Attempts.')),
      );
      mock.failNext(456);
      await expectLater(
          client.client.balance(), throwsA(isA<BannedException>()));
      mock.failNext(400, body: {'message': 'Nope'});
      await expectLater(
          client.client.balance(), _api<ApiException>(400, 'Nope'));

      mock.failNext(200,
          body: {'error': 'WARNING_LOW_BALANCE'}, path: 'v1/sale/order');
      expect((await client.client.balance()).balance, '100.00');
      await expectLater(
        client.sale.orderMany(period: 1, price: '2.50'),
        throwsA(isA<ApiException>()
            .having((e) => e.runtimeType, 'type', ApiException)
            .having((e) => e.status, 'status', 200)
            .having((e) => e.message, 'message', 'WARNING_LOW_BALANCE')),
      );
      expect(mock.orders(), isEmpty);
    });

    test('failNextTransport: a non-JSON body → TransportException, once',
        () async {
      final mock = MockOnlineProxy();
      final client = mock.client();
      mock.failNextTransport();
      await expectLater(
        client.client.balance(),
        throwsA(
            isA<TransportException>().having((e) => e.status, 'status', 502)),
      );
      mock.failNextTransport(status: 503, path: 'v1/config/fee');
      expect((await client.client.balance()).balance, '100.00');
      await expectLater(
        client.account.fee(),
        throwsA(
            isA<TransportException>().having((e) => e.status, 'status', 503)),
      );
      expect((await client.account.fee()).min, '0.30');
    });

    test(
        'setBalance / balance; addOffer; setStock throws for an unknown '
        'offer; options validated', () async {
      final mock = MockOnlineProxy()..setBalance('0.50');
      expect(mock.balance(), '0.50');
      expect(() => mock.setBalance('1.234'), throwsArgumentError);
      expect(() => mock.setStock('FR', ProxyType.private, 1), throwsStateError);
      expect(() => mock.advanceClock(-1), throwsRangeError);
      expect(() => MockOnlineProxy(balance: 'x'), throwsArgumentError);
      mock.addOffer(const MockOffer(
        country: 'FR',
        type: ProxyType.shared,
        operator: 'Orange',
        city: 'Paris',
        protocol: [Protocol.http],
        prices: {14: '0.40'},
        stock: 1,
      ));
      final [tariff] = await mock
          .client()
          .client
          .tariffs(const ProxyFilter(geoCountry: ['FR']));
      expect([tariff.period, tariff.price], [14, '0.40']);
    });

    test(
        'clock option sets the start; reset restores balance, offers, clock '
        'and clears orders and logs', () async {
      final mock = MockOnlineProxy(clock: DateTime.utc(2030, 5, 1, 12));
      final client = mock.client();
      final proxy =
          await client.client.order(filters: _de, period: 7, price: '12.00');
      expect([proxy.startAt, proxy.stopAt],
          ['2030-05-01T12:00:00.000000Z', '2030-05-08T12:00:00.000000Z']);
      mock
        ..advanceClock(100)
        ..failNext(500)
        ..setStock('DE', ProxyType.private, 0)
        ..reset();
      expect(mock.orders(), isEmpty);
      expect(mock.requests, isEmpty);
      expect(mock.balance(), '100.00');
      expect((await client.client.balance()).balance, '100.00');
      final again =
          await client.client.order(filters: _de, period: 7, price: '12.00');
      expect([again.id, again.startAt], [1, '2030-05-01T12:00:00.000000Z']);
    });

    test('orders() returns copies', () async {
      final (mock, _, proxy) = await _withProxy();
      final copy = mock.orders().single..stopAt = 0;
      expect(mock.orders().single.stopAt, greaterThan(0));
      expect(copy.id, proxy.id);
    });
  });
}
