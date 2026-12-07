import 'dart:async';
import 'dart:io';

import 'package:fake_async/fake_async.dart';
import 'package:onlineproxy/onlineproxy.dart';
import 'package:test/test.dart';

import 'helpers.dart';

final class _HangingTransport implements OnlineProxyTransport {
  @override
  Future<TransportResponse> send(TransportRequest request) =>
      Completer<TransportResponse>().future;
}

void main() {
  group('client options and encoding', () {
    test('packageVersion matches pubspec.yaml', () {
      final pubspec = File('pubspec.yaml').readAsStringSync();
      expect(
          RegExp(r'^version: (.+)$', multiLine: true).firstMatch(pubspec)![1],
          packageVersion);
    });

    test('sends the token as a Bearer header, Accept and User-Agent; no lang',
        () async {
      final (client, t) =
          fakeClient([json(fixture('get_api_client_v1_balance_200'))]);
      await client.client.balance();
      final call = t.last;
      expect(call.method, 'GET');
      expect(call.headers['Authorization'], 'Bearer test-key');
      expect(call.headers['Accept'], 'application/json');
      expect(
          call.headers['User-Agent'], 'onlineproxy-dart-api/$packageVersion');
      expect(call.headers.containsKey('Content-Type'), isFalse);
      expect(call.body, isNull);
      expect(query(call), isEmpty);
    });

    test('applies lang and a base URL without trailing slash', () async {
      final (client, t) = fakeClient(
        [
          json({'balance': '1.00'}),
        ],
        baseUrl: 'https://api.test/api',
        lang: 'ru',
      );
      await client.client.balance();
      final url = t.last.url;
      expect(
          '${url.origin}${url.path}', 'https://api.test/api/client/v1/balance');
      expect(query(t.last), [('lang', 'ru')]);
    });

    test('sends no Authorization header without a token', () async {
      for (final key in [null, '']) {
        final (client, t) = fakeClient([
          json({'balance': '1.00'}),
        ], apiKey: key);
        await client.client.balance();
        expect(t.last.headers.containsKey('Authorization'), isFalse);
      }
    });

    test('uses https://onlineproxy.io/api/ by default', () async {
      final t = FakeTransport([
        json({'balance': '1.00'}),
      ]);
      await OnlineProxy(apiKey: 'k', transport: t).client.balance();
      expect(t.last.url.toString(),
          'https://onlineproxy.io/api/client/v1/balance');
      expect(defaultBaseUrl, 'https://onlineproxy.io/api/');
    });

    test(
        'encodes lists with brackets, booleans as 1/0 and nested filters; '
        'omits empty values', () async {
      final (client, t) = fakeClient([
        json({'data': <Object>[]}),
        json(fixture('get_api_v1_sale_offer_200')),
      ]);
      await client.sale.pools(
        filter: const ProxyFilter(
          geoCountry: ['US', 'DE'],
          protocol: [Protocol.http],
        ),
        cityRotation: false,
      );
      expect(query(t.calls[0]), [
        ('geo_country[]', 'US'),
        ('geo_country[]', 'DE'),
        ('protocol[]', 'http'),
        ('city_rotation', '0'),
      ]);
      await client.sale.offer(
        filters: const OfferFilter(
          type: ProxyType.shared,
          geoCountry: ['US'],
          cityRotation: true,
        ),
        period: 7,
        price: '1.50',
        count: 3,
      );
      expect(query(t.calls[1]), [
        ('filters[geo_country][]', 'US'),
        ('filters[city_rotation]', '1'),
        ('filters[type]', 'shared'),
        ('period', '7'),
        ('price', '1.50'),
        ('count', '3'),
      ]);
    });

    test('rejects a non-positive path id before sending', () async {
      final (client, t) = fakeClient([]);
      await expectLater(client.client.proxy(0), throwsArgumentError);
      await expectLater(client.orders.rotate(-1), throwsArgumentError);
      expect(t.calls, isEmpty);
    });

    test('close() leaves a transport it does not own alone', () {
      final (client, _) = fakeClient([]);
      client.close(); // FakeTransport has nothing to close; must not throw
    });
  });

  group('response handling', () {
    test('401 → AuthException with the server message', () async {
      final (client, _) = fakeClient([
        json(fixture('get_api_client_v1_balance_anon_401'), status: 401),
      ]);
      await expectLater(
        client.client.balance(),
        throwsA(isA<AuthException>()
            .having((e) => e.status, 'status', 401)
            .having((e) => e.message, 'message', 'Unauthenticated.')
            .having((e) => e.errors, 'errors', isEmpty)
            .having((e) => e.body, 'body', {'message': 'Unauthenticated.'})),
      );
    });

    test('403 → AuthException', () async {
      final (client, _) = fakeClient([
        json({'message': 'This action is unauthorized.'}, status: 403),
      ]);
      await expectLater(client.client.proxy(1), throwsA(isA<AuthException>()));
    });

    test('404 → NotFoundException', () async {
      final (client, _) = fakeClient([
        json(fixture('get_api_v1_proxy-recoveries_proxy_recovery_404'),
            status: 404),
      ]);
      await expectLater(
        client.orders.recovery(9),
        throwsA(isA<NotFoundException>()
            .having((e) => e.message, 'message', 'ProxyRecovery not found.')),
      );
    });

    test('422 → ValidationException with errors', () async {
      final (client, _) = fakeClient([
        json(fixture('get_api_v1_sale_offer_422'), status: 422),
      ]);
      await expectLater(
        client.sale.offer(
          filters: const OfferFilter(type: ProxyType.shared),
          period: 1,
          price: '1.00',
          count: 1,
        ),
        throwsA(isA<ValidationException>()
            .having((e) => e.status, 'status', 422)
            .having((e) => e.errors['filters.type'], 'errors',
                ['The filters.type field is required.'])),
      );
    });

    test('429 → RateLimitException with retryAfter, null without the header',
        () async {
      final (client, _) = fakeClient([
        json(fixture('post_api_client_v1_rotate_flow_429'),
            status: 429, headers: {'Retry-After': '120'}),
        json({
          'message': 'The limit of 25 active subscriptions has been reached'
        }, status: 429),
      ]);
      await expectLater(
        client.client.rotate('t' * 64),
        throwsA(isA<RateLimitException>()
            .having((e) => e.retryAfter, 'retryAfter', 120)
            .having((e) => e.message, 'message',
                'Too many attempts. Try again in 120 seconds.')),
      );
      await expectLater(
        client.sale.subscribe(email: 'a@b.c'),
        throwsA(isA<RateLimitException>()
            .having((e) => e.retryAfter, 'retryAfter', isNull)),
      );
    });

    test('456 → BannedException', () async {
      final (client, _) = fakeClient([
        json({'message': 'Banned'}, status: 456),
      ]);
      await expectLater(
        client.client.balance(),
        throwsA(isA<BannedException>().having((e) => e.status, 'status', 456)),
      );
    });

    test('400 and 500 → ApiException; no message → the HTTP reason', () async {
      final (client, _) = fakeClient([
        json(fixture('get_api_client_v1_rotate_anon_400'), status: 400),
        json(<String, Object>{}, status: 500),
      ]);
      await expectLater(
        client.client.rotate('t' * 64),
        throwsA(isA<ApiException>()
            .having((e) => e.runtimeType, 'type', ApiException)
            .having((e) => e.message, 'message',
                "Proxy expired or doesn't exist.")),
      );
      await expectLater(client.client.balance(),
          throwsA(apiError(500, 'Internal Server Error')));
    });

    test('billing quirk: HTTP 200 {"error"} → ApiException with status 200',
        () async {
      final (client, _) = fakeClient([
        json({'error': 'Payment not found!'}),
        json({'error': 'WARNING_LOW_BALANCE'}),
      ]);
      await expectLater(
        client.sale.orderMany(period: 1, price: '1.00'),
        throwsA(isA<ApiException>()
            .having((e) => e.runtimeType, 'type', ApiException)
            .having((e) => e.status, 'status', 200)
            .having((e) => e.body, 'body', {'error': 'Payment not found!'})),
      );
      await expectLater(client.account.checkBalance('1.00', 1),
          throwsA(apiError(200, 'WARNING_LOW_BALANCE')));
    });

    test('a non-JSON body → TransportException with status and body excerpt',
        () async {
      final html = '<html>${'x' * 600}</html>';
      final (client, _) = fakeClient([
        raw(html, status: 502),
        raw('<html>ok</html>'),
      ]);
      await expectLater(
        client.client.balance(),
        throwsA(isA<TransportException>()
            .having((e) => e.status, 'status', 502)
            .having((e) => e.body, 'body', html.substring(0, 500))),
      );
      await expectLater(
        client.client.balance(),
        throwsA(
            isA<TransportException>().having((e) => e.status, 'status', 200)),
      );
    });

    test('a network failure → TransportException without status', () async {
      final (client, _) =
          fakeClient([const SocketException('connection refused')]);
      await expectLater(
        client.client.balance(),
        throwsA(isA<TransportException>()
            .having((e) => e.status, 'status', isNull)
            .having(
                (e) => e.message, 'message', startsWith('Network error: '))),
      );
    });

    test('times out after the default 30 s and raises TransportException', () {
      fakeAsync((async) {
        final client = OnlineProxy(apiKey: 'k', transport: _HangingTransport());
        Object? error;
        client.client.balance().then<void>((_) {}, onError: (Object e) {
          error = e;
        });
        async.elapse(const Duration(milliseconds: 29999));
        expect(error, isNull);
        async.elapse(const Duration(milliseconds: 1));
        expect(
          error,
          isA<TransportException>()
              .having((e) => e.status, 'status', isNull)
              .having((e) => e.message, 'message',
                  'Request timed out after 30000 ms'),
        );
      });
    });

    test('204 → no body parsing', () async {
      final (client, t) = fakeClient([empty(204)]);
      expect(await client.client.setFingerprint(5, null), isTrue);
      expect(path(t.last), 'client/v1/proxies/5/fingerprint');
    });

    test('exceptions are a sealed family', () {
      String kind(OnlineProxyException e) => switch (e) {
            ApiException() => 'api',
            TransportException() => 'transport',
          };
      expect(kind(const NotFoundException(404, 'x')), 'api');
      expect(kind(const TransportException('x')), 'transport');
      expect(const RateLimitException(429, 'x', retryAfter: 1).toString(),
          'RateLimitException(429): x');
    });
  });
}
