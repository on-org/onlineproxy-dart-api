import 'dart:convert';
import 'dart:math';

import '../client.dart';
import '../models/filters.dart';
import '../transport.dart';

part 'handlers.dart';
part 'state.dart';

/// Base URL of clients made by [MockOnlineProxy.client]. Never contacted:
/// the mock answers in-process.
const mockBaseUrl = 'https://mock.onlineproxy.invalid/api/';

/// In-process fake OnlineProxy API for tests: no network, no token, no money.
/// Time stands still unless [advanceClock] moves it.
///
/// It is an [OnlineProxyTransport] that answers like the real backend;
/// [client] returns a normal [OnlineProxy] wired to it. Control helpers
/// change stock, balance and time, queue failures and expose the state.
/// Deterministic: ids, logins, ports and rotation tokens come from a counter.
///
/// ```dart
/// final mock = MockOnlineProxy(balance: '10.00');
/// final client = mock.client();
/// final proxy = await client.client.order(
///     filters: const OrderFilter(geoCountry: ['DE']), period: 1, price: '2.50');
/// await client.client.rotate(proxy.rotateIpUrl!);
/// ```
final class MockOnlineProxy implements OnlineProxyTransport {
  /// Creates a mock.
  ///
  /// [apiKey] is the token it accepts as `Authorization: Bearer <apiKey>`.
  /// [balance] is the starting balance, USD, a decimal string. [offers]
  /// replaces [defaultMockOffers]. [clock] is the start of the mock clock
  /// (default 2026-01-01T00:00:00Z); it moves only with [advanceClock].
  /// Throws [ArgumentError] for a balance that is not a decimal string.
  MockOnlineProxy({
    String apiKey = 'mock-key',
    String balance = '100.00',
    List<MockOffer> offers = defaultMockOffers,
    DateTime? clock,
  }) : _state = _MockState(
          apiKey: apiKey,
          balance: _cents(balance, 'balance'),
          offers: offers,
          clock: clock == null
              ? _epoch
              : clock.toUtc().millisecondsSinceEpoch ~/ 1000,
        );

  final _MockState _state;

  /// The transport itself, for a client you build yourself (`OnlineProxy(
  /// transport: mock.transport)`). Any base URL works.
  OnlineProxyTransport get transport => this;

  /// A normal client wired to the mock. [apiKey] defaults to the mock's
  /// token; pass another one (or `''` for none) to test a wrong one.
  OnlineProxy client({
    String? apiKey,
    String? lang,
    Duration timeout = defaultTimeout,
  }) =>
      OnlineProxy(
        apiKey: apiKey ?? _state.apiKey,
        baseUrl: mockBaseUrl,
        lang: lang,
        timeout: timeout,
        transport: this,
      );

  /// Sets the balance, USD (`'5.00'`). Throws [ArgumentError] for a value
  /// that is not a decimal string with at most 2 decimals.
  void setBalance(String amount) => _state.balance = _cents(amount, 'amount');

  /// The balance, USD, as `client.balance()` reports it.
  String balance() => _fromCents(_state.balance);

  /// Puts an offer on sale.
  void addOffer(MockOffer offer) => _state.offers.add(_Offer(offer));

  /// Sets the stock of the offer of [country] and [type]. Throws
  /// [StateError] when there is none.
  void setStock(String country, ProxyType type, int n) {
    final offer = _state.offers
        .where((o) => o.offer.country == country && o.offer.type == type)
        .firstOrNull;
    if (offer == null) {
      throw StateError('MockOnlineProxy: no offer $country/${type.name}');
    }
    offer.stock = n;
  }

  /// Moves the clock forward: cooldowns run down and orders expire. Throws
  /// [RangeError] for a negative value.
  void advanceClock(int seconds) {
    RangeError.checkNotNegative(seconds, 'seconds');
    _state.now += seconds;
  }

  /// The order ends now: it moves to `proxies(expired: true)` and its
  /// operations answer 400. Throws [StateError] for an unknown order.
  void expire(int orderId) {
    final order = _state.orders[orderId];
    if (order == null) throw StateError('MockOnlineProxy: no order $orderId');
    order.stopAt = _state.now;
  }

  /// The next request (to [path] only, relative to `/api/`, e.g.
  /// `client/v1/order`, when given) answers [status] with [body]. Default
  /// bodies: `{"message": …}` per status, `{message, errors: {}}` for 422;
  /// 429 adds `Retry-After: 60`. `failNext(200, body: {'error':
  /// 'WARNING_LOW_BALANCE'})` reproduces the billing quirk.
  void failNext(int status, {Object? body, String? path}) =>
      _state.failures.add(_Failure(status, path: path, body: body));

  /// The next request (to [path] only, when given) fails at transport level:
  /// a non-JSON body with HTTP [status].
  void failNextTransport({int status = 502, String? path}) =>
      _state.failures.add(_Failure(status, path: path, transport: true));

  /// Bought orders, oldest first (copies).
  List<MockOrder> orders() => [for (final o in _state.orders.values) o._copy()];

  /// Every request received, in order.
  List<MockRequest> get requests => List.unmodifiable(_state.requests);

  /// Back to the constructor's state: balance, offers, clock; no orders, logs
  /// or failures.
  void reset() => _state.reset();

  @override
  Future<TransportResponse> send(TransportRequest request) async {
    final url = request.url;
    final at = url.path.indexOf('/api/');
    final query = <String, Object>{
      for (final MapEntry(:key, :value) in url.queryParametersAll.entries)
        key: key.endsWith('[]') ? List<String>.unmodifiable(value) : value.last,
    };
    final body = request.body;
    final req = MockRequest(
      method: request.method.toUpperCase(),
      path: at < 0
          ? (url.path.startsWith('/') ? url.path.substring(1) : url.path)
          : url.path.substring(at + 5),
      query: Map.unmodifiable(query),
      headers: Map.unmodifiable({
        for (final MapEntry(:key, :value) in request.headers.entries)
          key.toLowerCase(): value,
      }),
      body: body == null ? null : jsonDecode(body),
    );
    final state = _state..requests.add(req);

    final failure = state.takeFailure(req.path);
    if (failure != null) {
      if (failure.transport) {
        return _html(failure.status, 'Mock transport failure');
      }
      return _respond(_Reply(
        failure.status,
        json: failure.body ?? _defaultBody(failure.status),
        headers: failure.status == 429 ? const {'Retry-After': '60'} : const {},
      ));
    }

    var known = false;
    for (final route in _routes) {
      final match = route.pattern.firstMatch(req.path);
      if (match == null) continue;
      known = true;
      if (!route.methods.contains(req.method)) continue;
      if (!route.public &&
          req.headers['authorization'] != 'Bearer ${state.apiKey}') {
        return _respond(_fail(401, 'Unauthenticated.'));
      }
      final params = [
        for (var i = 1; i <= match.groupCount; i++) int.parse(match[i]!),
      ];
      return _respond(route.handler(state, req, params));
    }
    return known
        ? _respond(_fail(405, 'The method is not supported for this route.'))
        : _html(404, 'Not Found');
  }
}

int _cents(String amount, String name) =>
    _toCents(amount) ??
    (throw ArgumentError.value(
        amount, name, 'MockOnlineProxy: expected a decimal string like 2.50'));

TransportResponse _respond(_Reply reply) {
  if (reply.status == 204) {
    return TransportResponse(204, const [], headers: reply.headers);
  }
  final text = reply.text;
  if (text != null) {
    return TransportResponse.text(reply.status, text, headers: reply.headers);
  }
  return TransportResponse.text(reply.status, jsonEncode(reply.json),
      headers: {'Content-Type': 'application/json', ...reply.headers});
}

TransportResponse _html(int status, String body) => TransportResponse.text(
      status,
      '<html><body>$status $body</body></html>',
      headers: const {'Content-Type': 'text/html'},
    );
