part of 'mock.dart';

/// What the mock sells: one offer per country and type.
final class MockOffer {
  /// Creates an offer.
  const MockOffer({
    required this.country,
    required this.type,
    required this.operator,
    required this.city,
    this.region,
    required this.protocol,
    required this.prices,
    required this.stock,
    this.cityRotation,
  });

  /// ISO 3166-1 alpha-2.
  final String country;

  /// Proxy type.
  final ProxyType type;

  /// Mobile operator.
  final String operator;

  /// City.
  final String city;

  /// Region; `null` — the city.
  final String? region;

  /// Protocols the proxies support; a purchase gets the first one the
  /// filters allow.
  final List<Protocol> protocol;

  /// Period (days: 1, 7, 14 or 30) → price of one proxy, `'2.50'`.
  final Map<int, String> prices;

  /// Proxies in stock at the start.
  final int stock;

  /// Server rotation within the city; `null` — `true` for private, `false`
  /// for shared.
  final bool? cityRotation;
}

/// A bought proxy (order) as the mock stores it: a copy, changing it does not
/// affect the mock. Times are seconds since the Unix epoch; money is cents.
final class MockOrder {
  MockOrder._({
    required this.id,
    required this.proxyId,
    required this.country,
    required this.region,
    required this.city,
    required this.operator,
    required this.type,
    required this.protocol,
    required this.protocols,
    required this.login,
    required this.password,
    required this.host,
    required this.port,
    required this.token,
    required this.cityRotation,
    required this.price,
    required this.period,
    required this.periods,
    required this.batchOrderId,
    required this.startAt,
    required this.stopAt,
  }) : updatedAt = startAt;

  /// Order (= proxy) id.
  final int id;

  /// Equipment id.
  final int proxyId;

  /// Country.
  final String country;

  /// Region.
  final String region;

  /// City.
  final String city;

  /// Operator.
  final String operator;

  /// Proxy type.
  final ProxyType type;

  /// Current protocol.
  Protocol protocol;

  /// Protocols of the offer.
  final List<Protocol> protocols;

  /// Login.
  final String login;

  /// Password.
  final String password;

  /// Host.
  final String host;

  /// Port; a protocol change moves it.
  int port;

  /// Rotation token, 64 characters.
  final String token;

  /// Server rotation within the city is supported.
  final bool cityRotation;

  /// Automatic IP rotation, minutes.
  int rotateIpFreq = 0;

  /// City rotation, hours.
  int rotateCityFreq = 0;

  /// TCP-fingerprint profile; `null` — default.
  String? fingerprint;

  /// Price, cents.
  final int price;

  /// Days.
  final int period;

  /// Periods of the offer, for `prolong_period` validation.
  final List<int> periods;

  /// Auto-renewal period, days.
  int? prolongPeriod;

  /// The batch order that bought it.
  final int? batchOrderId;

  /// Start.
  final int startAt;

  /// End; `expire` and `advanceClock` make it pass.
  int stopAt;

  /// Last change.
  int updatedAt;

  /// Last `rotate?token=` (120 s window).
  int? rotatedByTokenAt;

  /// Last `orders/{id}/rotate` (60 s window).
  int? rotatedByOrderAt;

  /// Last `rotate-city` (180 s window).
  int? rotatedCityAt;

  /// Protocol changes so far (at most 2).
  int protocolChanges = 0;

  MockOrder _copy() => MockOrder._(
        id: id,
        proxyId: proxyId,
        country: country,
        region: region,
        city: city,
        operator: operator,
        type: type,
        protocol: protocol,
        protocols: List.unmodifiable(protocols),
        login: login,
        password: password,
        host: host,
        port: port,
        token: token,
        cityRotation: cityRotation,
        price: price,
        period: period,
        periods: List.unmodifiable(periods),
        batchOrderId: batchOrderId,
        startAt: startAt,
        stopAt: stopAt,
      )
        ..rotateIpFreq = rotateIpFreq
        ..rotateCityFreq = rotateCityFreq
        ..fingerprint = fingerprint
        ..prolongPeriod = prolongPeriod
        ..updatedAt = updatedAt
        ..rotatedByTokenAt = rotatedByTokenAt
        ..rotatedByOrderAt = rotatedByOrderAt
        ..rotatedCityAt = rotatedCityAt
        ..protocolChanges = protocolChanges;
}

/// One request the mock received.
final class MockRequest {
  /// Creates a log entry.
  const MockRequest({
    required this.method,
    required this.path,
    required this.query,
    required this.headers,
    this.body,
  });

  /// `GET`, `POST` or `PUT`.
  final String method;

  /// Path relative to `/api/`, e.g. `client/v1/balance`, `v1/sale/pools`.
  final String path;

  /// Query as sent: a `String`, or a `List<String>` for repeated `key[]`
  /// keys (`geo_country[]`).
  final Map<String, Object> query;

  /// Request headers, lowercase names.
  final Map<String, String> headers;

  /// Decoded JSON body, `null` without one.
  final Object? body;

  @override
  String toString() =>
      'MockRequest($method $path $query${body == null ? '' : ' $body'})';
}

/// A queued failure: the next matching request answers [status] with [body],
/// or a non-JSON body when [transport].
final class _Failure {
  const _Failure(this.status, {this.path, this.body, this.transport = false});

  final String? path;
  final int status;
  final Object? body;
  final bool transport;
}

/// An offer on sale with its current stock.
final class _Offer {
  _Offer(this.offer) : stock = offer.stock;

  final MockOffer offer;
  int stock;

  String get region => offer.region ?? offer.city;
  bool get cityRotation =>
      offer.cityRotation ?? offer.type == ProxyType.private;
}

final class _Recovery {
  const _Recovery(this.id, this.orderId, this.replaceAllowed, this.at);

  final int id;
  final int orderId;
  final bool replaceAllowed;
  final int at;
}

final class _Feedback {
  _Feedback(this.id, this.createdAt) : updatedAt = createdAt;

  final int id;
  bool? rating;
  String? review;
  final int createdAt;
  int updatedAt;
}

final class _Deferred {
  const _Deferred(this.id, this.filters, this.period, this.price, this.at);

  final int id;
  final Map<String, Object> filters;
  final int period;
  final int price;
  final int at;
}

final class _Subscription {
  const _Subscription(this.id, this.email, this.filters, this.period, this.at);

  final int id;
  final String email;
  final Map<String, Object> filters;
  final int? period;
  final int at;
}

const _userId = 1;
const _periods = [1, 7, 14, 30];
const _fingerprints = [
  'Windows 7',
  'Windows',
  'Linux',
  'MacOS X',
  'Android',
  'iOS (low speed!)',
];

/// 2026-01-01T00:00:00Z, seconds.
const _epoch = 1767225600;

/// The offers of a mock created without `offers`.
const defaultMockOffers = [
  MockOffer(
    country: 'DE',
    type: ProxyType.private,
    operator: 'Vodafone',
    city: 'Berlin',
    region: 'Land Berlin',
    protocol: [Protocol.http, Protocol.socks5],
    prices: {1: '2.50', 7: '12.00', 30: '40.00'},
    stock: 5,
  ),
  MockOffer(
    country: 'US',
    type: ProxyType.shared,
    operator: 'Verizon',
    city: 'New York',
    region: 'New York',
    protocol: [Protocol.http, Protocol.socks5],
    prices: {1: '0.90', 7: '5.00', 30: '18.00'},
    stock: 5,
  ),
];

final _money = RegExp(r'^(-?)(\d+)(?:\.(\d{1,2}))?$');

/// `'2.50'` → 250. Only plain decimals with at most 2 fraction digits;
/// anything else is `null`.
int? _toCents(Object? money) {
  if (money is! String) return null;
  final m = _money.firstMatch(money);
  if (m == null) return null;
  final cents =
      int.parse(m[2]!) * 100 + int.parse((m[3] ?? '').padRight(2, '0'));
  return m[1]!.isEmpty ? cents : -cents;
}

/// 250 → `'2.50'`.
String _fromCents(int cents) {
  final abs = cents.abs();
  return '${cents < 0 ? '-' : ''}${abs ~/ 100}.${(abs % 100).toString().padLeft(2, '0')}';
}

/// `YYYY-MM-DDTHH:MM:SS.000000Z`, the form the backend sends.
String _iso(int seconds) {
  final s = DateTime.fromMillisecondsSinceEpoch(seconds * 1000, isUtc: true)
      .toIso8601String();
  return '${s.substring(0, 19)}.000000Z';
}

/// The single owner of everything the fake API remembers: balance, offers,
/// orders (= proxies) with their rotation times and fingerprints,
/// recoveries, deferred orders, batch orders, subscriptions, feedback, the
/// failure queue, the request log, the id counter and the clock. Handlers
/// change it only through this object. Money is kept in integer cents.
final class _MockState {
  _MockState({
    required this.apiKey,
    required int balance,
    required List<MockOffer> offers,
    required int clock,
  })  : _startBalance = balance,
        _startOffers = List.unmodifiable(offers),
        _startClock = clock {
    reset();
  }

  final String apiKey;
  final int _startBalance;
  final List<MockOffer> _startOffers;
  final int _startClock;

  /// Cents.
  int balance = 0;
  final List<_Offer> offers = [];
  final Map<int, MockOrder> orders = {};
  final Map<int, _Recovery> recoveries = {};

  /// Order id → feedback.
  final Map<int, _Feedback> feedback = {};
  final List<_Deferred> deferred = [];
  final List<_Subscription> subscriptions = [];

  /// Batch order id → created at.
  final Map<int, int> batches = {};
  final List<MockRequest> requests = [];
  final List<_Failure> failures = [];

  /// Source of every id, login, port and token.
  int seq = 0;

  /// Seconds since the Unix epoch.
  int now = 0;

  void reset() {
    balance = _startBalance;
    offers
      ..clear()
      ..addAll(_startOffers.map(_Offer.new));
    orders.clear();
    recoveries.clear();
    feedback.clear();
    deferred.clear();
    subscriptions.clear();
    batches.clear();
    requests.clear();
    failures.clear();
    seq = 0;
    now = _startClock;
  }

  int nextId() => ++seq;

  /// Removes and returns the first queued failure that applies to [path].
  _Failure? takeFailure(String path) {
    final i = failures.indexWhere((f) => f.path == null || f.path == path);
    return i < 0 ? null : failures.removeAt(i);
  }

  /// Whether the order is running now (started, not expired).
  bool active(MockOrder order) => order.stopAt > now;

  /// Buys one proxy of [offer] for [period] at [price] cents: stock −1,
  /// balance −price.
  MockOrder buy(
    _Offer offer,
    int period,
    int price,
    Protocol protocol, [
    int? batchOrderId,
  ]) {
    final id = nextId();
    offer.stock--;
    balance -= price;
    final o = offer.offer;
    final order = MockOrder._(
      id: id,
      proxyId: 10000 + id,
      country: o.country,
      region: offer.region,
      city: o.city,
      operator: o.operator,
      type: o.type,
      protocol: protocol,
      protocols: List.unmodifiable(o.protocol),
      login: 'user$id',
      password: 'pass$id',
      host: 'proxy$id.mock.invalid',
      port: 10000 + id,
      token: 't${'$id'.padLeft(63, '0')}',
      cityRotation: offer.cityRotation,
      price: price,
      period: period,
      periods: [
        for (final p in _periods)
          if (o.prices.containsKey(p)) p,
      ],
      batchOrderId: batchOrderId,
      startAt: now,
      stopAt: now + period * 86400,
    );
    orders[id] = order;
    return order;
  }
}
