part of 'mock.dart';

// The mock's routes: method + path (relative to `/api/`) → handler. A handler
// gets the state, the request and the path parameters and returns the HTTP
// answer the real backend would send. Shapes follow `openapi/*.yml` and the
// live captures; behaviour follows CONVENTIONS.md "Backend facts". Auth,
// queued failures and unknown routes are the transport's job (`mock.dart`).

/// An HTTP answer of a handler: a JSON body, a text body, or none (204).
final class _Reply {
  const _Reply(this.status, {this.json, this.text, this.headers = const {}});

  final int status;
  final Object? json;
  final String? text;
  final Map<String, String> headers;
}

typedef _Handler = _Reply Function(
    _MockState state, MockRequest req, List<int> params);

final class _Route {
  const _Route(this.methods, this.pattern, this.handler, {this.public = false});

  final List<String> methods;
  final RegExp pattern;
  final _Handler handler;

  /// Answers without a bearer token.
  final bool public;
}

/// Wire filters, as in request bodies (`geo_country`, …, `city_rotation`).
final class _Filter {
  final Map<String, List<String>> lists = {};
  bool cityRotation = false;

  List<String> operator [](String key) => lists[key] ?? const [];
}

const _listKeys = [
  'geo_country',
  'geo_region',
  'geo_city',
  'geo_operator',
  'type',
  'protocol',
];
const _cityFreqs = [0, 2, 8, 12, 24];
const _minPrice = 30;
const _feePercent = 30;
const _perPage = 15;
const _site = 'https://onlineproxy.io/api/';
const _maxSubscriptions = 25;

// ----- replies -----

_Reply _ok(Object? json, [int status = 200]) => _Reply(status, json: json);

_Reply _fail(int status, String message, [Map<String, String>? headers]) =>
    _Reply(status, json: {'message': message}, headers: headers ?? const {});

_Reply _notFound([String model = 'Order']) => _fail(404, '$model not found.');

/// 422 in Laravel's shape: `message` is the first error plus
/// "(and N more errors)".
_Reply _invalid(Map<String, List<String>> errors) {
  final all = errors.values.expand((v) => v).toList();
  final more = all.length - 1;
  final message = more > 0
      ? '${all.first} (and $more more error${more > 1 ? 's' : ''})'
      : all.isEmpty
          ? 'The given data was invalid.'
          : all.first;
  return _Reply(422, json: {'message': message, 'errors': errors});
}

/// 429 for a per-proxy cooldown: remaining seconds in the message and
/// `Retry-After`.
_Reply? _cooldown(_MockState state, int? last, int window) {
  if (last == null || state.now - last >= window) return null;
  final left = window - (state.now - last);
  return _fail(429, 'Too many attempts. Try again in $left seconds.',
      {'Retry-After': '$left'});
}

// ----- request reading -----

Map<String, Object?> _bodyOf(MockRequest req) =>
    req.body is Map ? (req.body! as Map).cast<String, Object?>() : const {};

/// Values of `key[]` in the query.
List<String> _qlist(MockRequest req, String key) =>
    switch (req.query['$key[]']) {
      final List<String> v => v,
      final String v => [v],
      _ => const [],
    };

String? _qone(MockRequest req, String key) => switch (req.query[key]) {
      final List<String> v => v.isEmpty ? null : v.first,
      final String v => v,
      _ => null,
    };

const _boolTrue = ['1', 'true', 'on', 'yes'];
const _boolAny = [..._boolTrue, '0', 'false', 'off', 'no'];

_Filter _queryFilter(MockRequest req, [String prefix = '']) {
  final f = _Filter();
  for (final k in _listKeys) {
    final values = _qlist(req, prefix.isEmpty ? k : '$prefix[$k]');
    if (values.isNotEmpty) f.lists[k] = values;
  }
  return f;
}

/// `filters` of a JSON body: 422 errors when a list is not an array.
_Filter _bodyFilter(
    Map<String, Object?> body, Map<String, List<String>> errors) {
  final f = _Filter();
  final raw = body['filters'];
  if (raw == null) return f;
  if (raw is! Map) {
    errors['filters'] = ['The filters field must be an array.'];
    return f;
  }
  for (final k in _listKeys) {
    final v = raw[k];
    if (v == null) continue;
    if (v is! List || v.any((x) => x is! String)) {
      errors['filters.$k'] = ['The filters.$k field must be an array.'];
    } else if (v.isNotEmpty) {
      f.lists[k] = v.cast<String>();
    }
  }
  if (raw.containsKey('city_rotation')) {
    final v = raw['city_rotation'];
    if (v is bool) {
      f.cityRotation = v;
    } else if (_boolAny.contains('$v')) {
      f.cityRotation = _boolTrue.contains('$v');
    } else {
      errors['filters.city_rotation'] = [
        'The filters.city_rotation field must be true or false.',
      ];
    }
  }
  return f;
}

/// Laravel's `integer` + `in` rule on a body or query value.
int? _intIn(Object? value, List<int> allowed) {
  final n = switch (value) {
    final int v => v,
    final double v when v == v.truncateToDouble() => v.toInt(),
    final String v when RegExp(r'^-?\d+$').hasMatch(v) => int.parse(v),
    _ => null,
  };
  return n != null && allowed.contains(n) ? n : null;
}

final _priceFormat = RegExp(r'^\d+(\.\d{1,2})?$');

/// A money string from the body (a JSON number is rejected) or the query:
/// positive, ≤ 999999.99, cents.
int _price(Object? value, Map<String, List<String>> errors) {
  if (value == null || value == '') {
    errors['price'] = ['The price field is required.'];
    return 0;
  }
  final cents =
      value is String && _priceFormat.hasMatch(value) ? _toCents(value) : null;
  if (cents == null || cents <= 0 || cents > 99999999) {
    errors['price'] = ['The price field format is invalid.'];
    return 0;
  }
  return cents;
}

int? _period(Object? value, Map<String, List<String>> errors,
    {bool required = true}) {
  if (value == null || value == '') {
    if (required) errors['period'] = ['The period field is required.'];
    return null;
  }
  final p = _intIn(value, _periods);
  if (p == null) errors['period'] = ['The selected period is invalid.'];
  return p;
}

// ----- catalog -----

bool _matches(_Offer offer, _Filter f) {
  bool has(String key, String value) =>
      f[key].isEmpty || f[key].contains(value);
  final o = offer.offer;
  return has('geo_country', o.country) &&
      has('geo_region', offer.region) &&
      has('geo_city', o.city) &&
      has('geo_operator', o.operator) &&
      has('type', o.type.name) &&
      (f['protocol'].isEmpty ||
          o.protocol.any((p) => f['protocol'].contains(p.name))) &&
      (!f.cityRotation || offer.cityRotation);
}

List<_Offer> _inStock(_MockState state, _Filter f) => [
      for (final o in state.offers)
        if (o.stock > 0 && _matches(o, f)) o
    ];

int? _offerPrice(_Offer offer, int period) =>
    _toCents(offer.offer.prices[period]);

/// Minimum price of [period] among [offers], cents; `null` when none sells
/// it.
int? _minPriceOf(List<_Offer> offers, int period) {
  final prices = [
    for (final o in offers)
      if (_offerPrice(o, period) case final int c) c,
  ];
  return prices.isEmpty ? null : prices.reduce(min);
}

List<T> _unique<T>(Iterable<T> values, [String Function(T v)? key]) {
  final seen = <String>{};
  return [
    for (final v in values)
      if (seen.add(key == null ? '$v' : key(v))) v,
  ];
}

/// The protocol a purchase gets: the first one of the offer the filter
/// allows.
Protocol _pickProtocol(_Offer offer, _Filter f) {
  final protocols = offer.offer.protocol;
  for (final p in protocols) {
    if (f['protocol'].isEmpty || f['protocol'].contains(p.name)) return p;
  }
  return protocols.isEmpty ? Protocol.http : protocols.first;
}

Map<String, Object> _saleFilters(_Filter f) => {
      for (final k in _listKeys) k: f[k],
      'city_rotation': f.cityRotation,
    };

// ----- views -----

Map<String, Object?> _proxyView(MockOrder o) => {
      'id': o.id,
      'login': o.login,
      'password': o.password,
      'protocol': o.protocol.name,
      'host': o.host,
      'port': o.port,
      'geo_country': o.country,
      'geo_city': o.city,
      'geo_operator': o.operator,
      'private': o.type == ProxyType.private,
      'rotate_ip_url': '${_site}client/v1/rotate?token=${o.token}',
      'rotate_ip_freq': o.rotateIpFreq,
      'rotate_ip_freq_options': null,
      'city_rotation': o.cityRotation,
      'rotate_city_freq': o.rotateCityFreq,
      'start_at': _iso(o.startAt),
      'stop_at': _iso(o.stopAt),
    };

Map<String, Object?> _orderView(MockOrder o) {
  final fee = max(_minPrice, (o.price * _feePercent / 100).round());
  final rotatedAt = max(o.rotatedByTokenAt ?? -1, o.rotatedByOrderAt ?? -1);
  return {
    'id': o.id,
    'proxy_id': o.proxyId,
    'user_id': _userId,
    'login': o.login,
    'password': o.password,
    'protocol': o.protocol.name,
    'host': o.host,
    'port': o.port,
    'ip_version': 'IPv4',
    'private': o.type == ProxyType.private,
    'geo_country': o.country,
    'geo_region': o.region,
    'geo_city': o.city,
    'geo_operator': o.operator,
    'rotate_ip_token': o.token,
    'rotate_ip_freq': o.rotateIpFreq,
    'ip_rotated_at': rotatedAt < 0 ? null : _iso(rotatedAt),
    'city_rotation': o.cityRotation,
    'rotate_city_freq': o.rotateCityFreq,
    'city_rotated_at': o.rotatedCityAt == null ? null : _iso(o.rotatedCityAt!),
    'credentials_changed_at': null,
    'credentials_change_seen_at': null,
    'fingerprint': o.fingerprint,
    'price': _fromCents(o.price),
    'fee': _fromCents(fee),
    'income': _fromCents(o.price - fee),
    'bonus': null,
    'prolong_period': o.prolongPeriod,
    'prolong_status': null,
    'prolong_order_id': null,
    'period': o.period,
    'batch_order_id': o.batchOrderId,
    'stop_at': _iso(o.stopAt),
    'created_at': _iso(o.startAt),
    'updated_at': _iso(o.updatedAt),
  };
}

Map<String, Object?> _buyerOrderView(MockOrder o) => {
      ..._orderView(o),
      'proxy': {'id': o.proxyId, 'hostname': null},
      'cashback': null,
      'debit_bonus_transaction': null,
      'credit_bonus_transaction': null,
    };

// ----- client API -----

_Reply _filters(_MockState s, MockRequest req, List<int> _) {
  final offers = _inStock(s, _queryFilter(req));
  final countries = _unique(offers.map((o) => o.offer.country));
  // The backend de-duplicates with array_unique and keeps the keys: the
  // object form for > 2 countries.
  final Object geoCountry = countries.length > 2
      ? {for (var i = 0; i < countries.length; i++) '${i * 2}': countries[i]}
      : countries;
  return _ok({
    'geo_country': geoCountry,
    'geo_region': _unique(offers.map((o) => o.region)),
    'geo_city': _unique(
      offers.map(
          (o) => {'geo_city': o.offer.city, 'geo_country': o.offer.country}),
      (c) => '${c['geo_city']}|${c['geo_country']}',
    ),
    'geo_operator': _unique(
      offers.map((o) =>
          {'geo_operator': o.offer.operator, 'geo_country': o.offer.country}),
      (c) => '${c['geo_operator']}|${c['geo_country']}',
    ),
    'type': _unique(offers.map((o) => o.offer.type.name)),
    'protocol':
        _unique(offers.expand((o) => o.offer.protocol.map((p) => p.name))),
  });
}

_Reply _tariffs(_MockState s, MockRequest req, List<int> _) {
  final offers = _inStock(s, _queryFilter(req));
  return _ok([
    for (final p in _periods)
      if (_minPriceOf(offers, p) case final int cents)
        {'period': p, 'price': _fromCents(cents)},
  ]);
}

_Reply _order(_MockState state, MockRequest req, List<int> _) {
  final body = _bodyOf(req);
  final errors = <String, List<String>>{};
  final f = _bodyFilter(body, errors);
  final p = _period(body['period'], errors);
  final cents = _price(body['price'], errors);
  if (errors.isNotEmpty) return _invalid(errors);

  final offers = _inStock(state, f);
  final minimum = _minPriceOf(offers, p!);
  final offer = offers.where((o) => _offerPrice(o, p) == minimum).firstOrNull;
  if (offer == null || minimum != cents) {
    return _fail(400, 'No proxies available to order');
  }
  if (state.balance < cents) return _fail(400, 'Low Balance');
  return _ok(
      _proxyView(state.buy(offer, p, cents, _pickProtocol(offer, f))), 201);
}

_Reply _proxies(_MockState s, MockRequest req, List<int> _) {
  final expired = _qone(req, 'expired');
  if (expired != null && expired != '0' && expired != '1') {
    return _invalid({
      'expired': ['The selected expired is invalid.'],
    });
  }
  return _ok([
    for (final o in s.orders.values)
      if (expired == '1' ? !s.active(o) : s.active(o)) _proxyView(o),
  ]);
}

void _updateFreqs(
    MockOrder o, Map<String, Object?> body, Map<String, List<String>> errors) {
  if (body.containsKey('rotate_ip_freq')) {
    final v = body['rotate_ip_freq'];
    if (v is! int) {
      errors['rotate_ip_freq'] = [
        'The rotate ip freq field must be an integer.'
      ];
    } else if (v > 60) {
      errors['rotate_ip_freq'] = [
        'The rotate ip freq must not be greater than 60.'
      ];
    } else if (v < 0) {
      errors['rotate_ip_freq'] = ['The rotate ip freq must be at least 0.'];
    }
  }
  if (body.containsKey('rotate_city_freq')) {
    final v = _intIn(body['rotate_city_freq'], _cityFreqs);
    if (v == null) {
      errors['rotate_city_freq'] = [
        'The selected rotate city freq is invalid.'
      ];
    } else if (v != 0 && !o.cityRotation) {
      errors['rotate_city_freq'] = [
        'Proxy does not support server rotation within the city.',
      ];
    }
  }
}

void _applyFreqs(_MockState state, MockOrder o, Map<String, Object?> body) {
  if (body['rotate_ip_freq'] case final int v) o.rotateIpFreq = v;
  if (_intIn(body['rotate_city_freq'], _cityFreqs) case final int v) {
    o.rotateCityFreq = v;
  }
  o.updatedAt = state.now;
}

_Reply _updateProxy(_MockState state, MockRequest req, MockOrder o) {
  final body = _bodyOf(req);
  final errors = <String, List<String>>{};
  _updateFreqs(o, body, errors);
  if (errors.isNotEmpty) return _invalid(errors);
  if (!state.active(o)) return _fail(400, 'Proxy expired.');
  _applyFreqs(state, o, body);
  return _ok(_proxyView(o));
}

_Reply _rotateCity(_MockState state, MockRequest _, MockOrder o) {
  if (!o.cityRotation) {
    return _fail(
        400, 'Proxy does not support server rotation within the city.');
  }
  if (!state.active(o)) return _fail(400, 'Order is not on sale');
  final wait = _cooldown(state, o.rotatedCityAt, 180);
  if (wait != null) return wait;
  o.rotatedCityAt = state.now;
  return _ok(
      {'message': 'Proxy server within the city will be changed soon.'}, 202);
}

_Reply _fingerprintProfiles(_MockState _, MockRequest __, MockOrder o) {
  if (o.type != ProxyType.private) {
    return _fail(400, "Provider doesn't support fingerprint.");
  }
  return _ok({'profiles': _fingerprints, 'current': o.fingerprint});
}

_Reply _setFingerprint(_MockState state, MockRequest req, MockOrder o) {
  final body = _bodyOf(req);
  if (!body.containsKey('fingerprint')) {
    return _invalid({
      'fingerprint': ['The fingerprint field must be present.'],
    });
  }
  final value = body['fingerprint'];
  if (o.type != ProxyType.private) {
    return value == null
        ? _fail(400, "Provider doesn't support fingerprint.")
        : _invalid({
            'fingerprint': ["Provider doesn't support fingerprint."],
          });
  }
  if (value != null && (value is! String || !_fingerprints.contains(value))) {
    return _invalid({
      'fingerprint': ['Invalid fingerprint value.'],
    });
  }
  if (!state.active(o)) return _fail(400, 'Order is not on sale');
  o.fingerprint = value as String?;
  o.updatedAt = state.now;
  return const _Reply(204);
}

_Reply _rotateByToken(_MockState state, MockRequest req, List<int> _) {
  final token = _bodyOf(req)['token'] ?? _qone(req, 'token');
  if (token == null || token == '') {
    return _invalid({
      'token': ['The token field is required.'],
    });
  }
  if (token is! String) {
    return _invalid({
      'token': ['The token field must be a string.'],
    });
  }
  if (token.length != 64) {
    return _invalid({
      'token': ['The token field must be 64 characters.'],
    });
  }
  final o = state.orders.values.where((x) => x.token == token).firstOrNull;
  if (o == null || !state.active(o)) {
    return _fail(400, "Proxy expired or doesn't exist.");
  }
  final wait = _cooldown(state, o.rotatedByTokenAt, 120);
  if (wait != null) return wait;
  o.rotatedByTokenAt = state.now;
  return _ok({'message': 'Proxy IP-address will be rotated soon.'}, 202);
}

// ----- sale -----

_Reply _catalog(_MockState state, MockRequest _, List<int> __) {
  final countries = _unique(state.offers.map((o) => o.offer.country));
  const types = [ProxyType.shared, ProxyType.private];
  String? priceOf(String country, ProxyType type, List<int> periods) {
    final offers = [
      for (final o in state.offers)
        if (o.offer.country == country && o.offer.type == type && o.stock > 0)
          o,
    ];
    final prices = [
      for (final p in periods)
        if (_minPriceOf(offers, p) case final int c) c,
    ];
    return prices.isEmpty ? null : _fromCents(prices.reduce(min));
  }

  List<Map<String, Object?>> typesOf(String country, List<int> periods) => [
        for (final type in types)
          {'type': type.name, 'price': priceOf(country, type, periods)},
      ];

  return _ok([
    for (final country in countries)
      {
        'country': country,
        'types': typesOf(country, const [1, 7, 30]),
        'periods': [
          for (final p in const [1, 7, 30])
            {
              'period': p,
              'types': typesOf(country, [p])
            },
        ],
      },
  ]);
}

_Reply _countries(_MockState s, MockRequest _, List<int> __) =>
    _ok({'data': _unique(s.offers.map((o) => o.offer.country))..sort()});

_Reply _pools(_MockState state, MockRequest req, List<int> _) {
  final errors = <String, List<String>>{};
  final p = _period(_qone(req, 'period'), errors, required: false);
  final rotation = _qone(req, 'city_rotation');
  if (rotation != null && !_boolAny.contains(rotation)) {
    errors['city_rotation'] = [
      'The city rotation field must be true or false.'
    ];
  }
  if (errors.isNotEmpty) return _invalid(errors);
  final f = _queryFilter(req)
    ..cityRotation = rotation != null && _boolTrue.contains(rotation);
  final items = <Map<String, Object>>[];
  for (final period in p == null ? _periods : [p]) {
    for (final o in _inStock(state, f)) {
      final cents = _offerPrice(o, period);
      if (cents == null) continue;
      final price = _fromCents(cents);
      final same = items.where((i) {
        final filters = i['filters']! as Map;
        return i['period'] == period &&
            filters['geo_country'] == o.offer.country &&
            filters['type'] == o.offer.type.name &&
            i['price'] == price;
      }).firstOrNull;
      if (same != null) {
        same['count'] = (same['count']! as int) + o.stock;
      } else {
        items.add({
          'filters': {
            'geo_country': o.offer.country,
            'type': o.offer.type.name
          },
          'count': o.stock,
          'price': price,
          'period': period,
        });
      }
    }
  }
  return _ok({'data': items});
}

/// In-stock offers of the pool with exactly [cents] for [period], and their
/// total stock.
(List<_Offer>, int) _pool(_MockState state, _Filter f, int period, int cents) {
  final offers = [
    for (final o in _inStock(state, f))
      if (_offerPrice(o, period) == cents) o,
  ];
  return (offers, offers.fold(0, (n, o) => n + o.stock));
}

_Reply _offer(_MockState state, MockRequest req, List<int> _) {
  final errors = <String, List<String>>{};
  final type = _qone(req, 'filters[type]');
  if (type == null || type.isEmpty) {
    errors['filters.type'] = ['The filters.type field is required.'];
  } else if (type != 'private' && type != 'shared') {
    errors['filters.type'] = ['The selected filters.type is invalid.'];
  }
  final p = _period(_qone(req, 'period'), errors);
  final cents = _price(_qone(req, 'price'), errors);
  final countRaw = _qone(req, 'count');
  final count = countRaw == null ? null : _intIn(countRaw, _range(1, 10));
  if (countRaw == null) {
    errors['count'] = ['The count field is required.'];
  } else if (count == null) {
    errors['count'] = ['The count field must be between 1 and 10.'];
  }
  if (errors.isNotEmpty) return _invalid(errors);

  final rotation = _qone(req, 'filters[city_rotation]');
  final f = _queryFilter(req, 'filters')
    ..lists['type'] = [type!]
    ..cityRotation = rotation != null && _boolTrue.contains(rotation);
  final (offers, stock) = _pool(state, f, p!, cents);
  if (stock < count!) return _fail(400, 'No proxies available to order');
  final isPrivate = type == 'private';
  return _ok({
    'geo_city': _unique(offers.map((o) => o.offer.city)),
    'geo_operator': _unique(offers.map((o) => o.offer.operator)),
    'rotate': isPrivate
        ? {'configurable': true, 'freq': null}
        : {
            'configurable': false,
            'freq': [5, 10, 15],
          },
    'network': ['4g'],
    'vpn': false,
    'fingerprint_supported': isPrivate,
  });
}

List<int> _range(int from, int to) => [for (var i = from; i <= to; i++) i];

/// Body of `sale/order` and `deferred-orders`: filters, period, price,
/// showcase ids.
(_Filter, int?, int, Map<String, List<String>>) _saleBody(MockRequest req) {
  final body = _bodyOf(req);
  final errors = <String, List<String>>{};
  final f = _bodyFilter(body, errors);
  final p = _period(body['period'], errors);
  final cents = _price(body['price'], errors);
  final hasProxy = body['proxy_id'] != null;
  final hasShop = body['referrer_shop_id'] != null;
  if (hasProxy && !hasShop) {
    errors['referrer_shop_id'] = [
      'The referrer shop id field is required when proxy id is present.',
    ];
  }
  if (hasShop && !hasProxy) {
    errors['proxy_id'] = [
      'The proxy id field is required when referrer shop id is present.',
    ];
  }
  // Showcases are not modelled: no proxy belongs to a seller.
  if (hasProxy && hasShop) errors['proxy_id'] = ['The proxy_id is invalid.'];
  return (f, p, cents, errors);
}

_Reply _saleOrder(_MockState state, MockRequest req, List<int> _) {
  final (f, p, cents, errors) = _saleBody(req);
  if (errors.isNotEmpty) return _invalid(errors);
  final (offers, _) = _pool(state, f, p!, cents);
  if (offers.isEmpty || cents < _minPrice) {
    return _fail(400, 'No proxies available to order');
  }
  if (state.balance < cents) return _fail(400, 'Insufficient funds.');
  final offer = offers.first;
  return _ok({
    'data': _orderView(state.buy(offer, p, cents, _pickProtocol(offer, f))),
  }, 201);
}

_Reply _batchOrder(_MockState state, MockRequest req, List<int> _) {
  final body = _bodyOf(req);
  final errors = <String, List<String>>{};
  final f = _bodyFilter(body, errors);
  final p = _period(body['period'], errors);
  final cents = _price(body['price'], errors);
  final count = _intIn(body['count'], _range(2, 10));
  if (body['count'] == null) {
    errors['count'] = ['The count field is required.'];
  } else if (count == null) {
    errors['count'] = ['The count field must be between 2 and 10.'];
  }
  if (errors.isNotEmpty) return _invalid(errors);

  final (offers, stock) = _pool(state, f, p!, cents);
  if (stock < count! || cents < _minPrice) {
    return _fail(400, 'No proxies available to order');
  }
  if (state.balance < cents * count) return _fail(400, 'Insufficient funds.');
  // The real job runs in the background; the mock buys all `count` at once
  // (all or nothing).
  final id = state.nextId();
  state.batches[id] = state.now;
  for (var i = 0; i < count; i++) {
    final o = offers.firstWhere((x) => x.stock > 0);
    state.buy(o, p, cents, _pickProtocol(o, f), id);
  }
  return _ok({
    'data': {
      'id': id,
      'user_id': _userId,
      'filters': _saleFilters(f),
      'period': p,
      'price': _fromCents(cents),
      'count': count,
      'status': 'new',
      'created_at': _iso(state.now),
      'updated_at': _iso(state.now),
    },
  }, 201);
}

final _email = RegExp(r'^[^@\s]+@[^@\s]+$');

_Reply _subscribe(_MockState state, MockRequest req, List<int> _) {
  final body = _bodyOf(req);
  final errors = <String, List<String>>{};
  final f = _bodyFilter(body, errors);
  final p = _period(body['period'], errors, required: false);
  final email = body['email'];
  if (email == null || email == '') {
    errors['email'] = ['The email field is required.'];
  } else if (email is! String || !_email.hasMatch(email)) {
    errors['email'] = ['The email field must be a valid email address.'];
  }
  if (errors.isNotEmpty) return _invalid(errors);

  final stocked = _inStock(state, f).any(
      (o) => p == null ? o.offer.prices.isNotEmpty : _offerPrice(o, p) != null);
  if (stocked) return _fail(400, 'Proxy in stock');
  final filters = _saleFilters(f);
  Map<String, Object?> view(_Subscription s) => {
        'id': s.id,
        'user_id': _userId,
        'email': s.email,
        'filters': s.filters,
        'period': s.period,
        'check_at': null,
        'satisfied_at': null,
        'created_at': _iso(s.at),
        'updated_at': _iso(s.at),
      };
  final key = jsonEncode(filters);
  final same = state.subscriptions
      .where((s) =>
          s.email == email && s.period == p && jsonEncode(s.filters) == key)
      .firstOrNull;
  if (same != null) return _ok({'data': view(same)});
  if (state.subscriptions.length >= _maxSubscriptions) {
    return _fail(429, 'The limit of 25 active subscriptions has been reached');
  }
  final sub =
      _Subscription(state.nextId(), email! as String, filters, p, state.now);
  state.subscriptions.add(sub);
  return _ok({'data': view(sub)}, 201);
}

Map<String, Object?> _deferredView(_Deferred d) => {
      'id': d.id,
      'user_id': _userId,
      'payment_order_id': null,
      'shop_user_id': null,
      'proxy_id': null,
      'filters': d.filters,
      'period': d.period,
      'price': _fromCents(d.price),
      'test_allow_real': false,
      // Nothing links it to a top-up in the mock, so it stays `new`.
      'status': 'new',
      'order_id': null,
      'created_at': _iso(d.at),
      'updated_at': _iso(d.at),
    };

const _deferredStatuses = [
  'new',
  'pending',
  'success',
  'missing',
  'low_balance',
  'failed',
  'expired',
];

_Reply _deferredOrders(_MockState state, MockRequest req, List<int> _) {
  final status = _qone(req, 'status');
  final recent = _qone(req, 'recent');
  final errors = <String, List<String>>{};
  if (status != null && !_deferredStatuses.contains(status)) {
    errors['status'] = ['The selected status is invalid.'];
  }
  if (recent != null && recent != '0' && recent != '1') {
    errors['recent'] = ['The recent field must be true or false.'];
  }
  if (errors.isNotEmpty) return _invalid(errors);
  return _ok({
    'data': [
      for (final d in state.deferred)
        if ((status == null || status == 'new') &&
            (recent != '1' || state.now - d.at <= 30 * 60))
          _deferredView(d),
    ],
  });
}

_Reply _createDeferredOrder(_MockState state, MockRequest req, List<int> _) {
  final (f, p, cents, errors) = _saleBody(req);
  if (errors.isNotEmpty) return _invalid(errors);
  if (_pool(state, f, p!, cents).$1.isEmpty) {
    return _fail(400, 'No proxies available to order');
  }
  final d = _Deferred(state.nextId(), _saleFilters(f), p, cents, state.now);
  state.deferred.add(d);
  return _ok({'data': _deferredView(d)}, 201);
}

// ----- orders -----

final _zone = RegExp(r'([zZ]|[+-]\d{2}:?\d{2})$');

/// `from`/`to` as seconds; a value without an offset is UTC+3, as on the
/// backend.
int? _parseTime(String value) {
  final withZone = _zone.hasMatch(value)
      ? value
      : '${value.contains('T') || value.contains(' ') ? value : '${value}T00:00:00'}+03:00';
  final t = DateTime.tryParse(withZone.replaceFirst(' ', 'T'));
  return t == null ? null : t.millisecondsSinceEpoch ~/ 1000;
}

_Reply _listOrders(_MockState state, MockRequest req, List<int> _) {
  final errors = <String, List<String>>{};
  final bounds = <String, int?>{'from': null, 'to': null};
  for (final key in const ['from', 'to']) {
    final v = _qone(req, key);
    if (v == null) continue;
    bounds[key] = _parseTime(v);
    if (bounds[key] == null) {
      errors[key] = ['The $key field must be a valid date.'];
    }
  }
  if (errors.isNotEmpty) return _invalid(errors);
  final page = max(1, int.tryParse(_qone(req, 'page') ?? '') ?? 1);
  final from = bounds['from'];
  final to = bounds['to'];
  final all = [
    for (final o in state.orders.values)
      if ((from == null || o.startAt >= from) &&
          (to == null || o.startAt <= to))
        o,
  ]..sort((a, b) => b.id - a.id);
  final total = all.length;
  final lastPage = max(1, (total / _perPage).ceil());
  final start = min((page - 1) * _perPage, total);
  final data = [
    for (final o in all.sublist(start, min(start + _perPage, total)))
      _buyerOrderView(o),
  ];
  const path = '${_site}v1/orders/buyer';
  String url(int n) => '$path?page=$n';
  return _ok({
    'data': data,
    'links': {
      'first': url(1),
      'last': url(lastPage),
      'prev': page > 1 ? url(page - 1) : null,
      'next': page < lastPage ? url(page + 1) : null,
    },
    'meta': {
      'current_page': page,
      'from': data.isEmpty ? null : (page - 1) * _perPage + 1,
      'last_page': lastPage,
      'links': [
        {
          'url': page > 1 ? url(page - 1) : null,
          'label': '&laquo; Previous',
          'page': page > 1 ? page - 1 : null,
          'active': false,
        },
        for (var i = 1; i <= lastPage; i++)
          {'url': url(i), 'label': '$i', 'page': i, 'active': i == page},
        {
          'url': page < lastPage ? url(page + 1) : null,
          'label': 'Next &raquo;',
          'page': page < lastPage ? page + 1 : null,
          'active': false,
        },
      ],
      'path': path,
      'per_page': _perPage,
      'to': data.isEmpty ? null : (page - 1) * _perPage + data.length,
      'total': total,
    },
  });
}

_Reply _updateOrder(_MockState state, MockRequest req, MockOrder o) {
  final body = _bodyOf(req);
  final errors = <String, List<String>>{};
  _updateFreqs(o, body, errors);
  final prolong = body['prolong_period'];
  if (prolong != null && _intIn(prolong, o.periods) == null) {
    errors['prolong_period'] = [
      'The selected renewal period is not available.'
    ];
  }
  if (errors.isNotEmpty) return _invalid(errors);
  if (!state.active(o)) return _fail(400, 'Proxy expired.');
  _applyFreqs(state, o, body);
  if (body.containsKey('prolong_period')) {
    o.prolongPeriod = prolong == null ? null : _intIn(prolong, o.periods);
  }
  return _ok({'data': _orderView(o)});
}

_Reply _rotateOrder(_MockState state, MockRequest _, MockOrder o) {
  if (!state.active(o)) return _fail(400, 'Order is not on sale');
  final wait = _cooldown(state, o.rotatedByOrderAt, 60);
  if (wait != null) return wait;
  o.rotatedByOrderAt = state.now;
  return _ok({'rotate_ip_available_in': 60}, 202);
}

_Reply _activeOnly(_MockState state, MockOrder o, _Reply Function() reply) =>
    state.active(o) ? reply() : _fail(400, 'Order is not on sale');

_Reply _credentials(_MockState state, MockRequest _, MockOrder o) =>
    _activeOnly(
        state,
        o,
        () => _ok({
              'data': {
                'protocol': o.protocol.name,
                'host': o.host,
                'port': o.port,
                'login': o.login,
                'password': o.password,
              },
            }));

_Reply _externalIp(_MockState state, MockRequest _, MockOrder o) =>
    _activeOnly(state, o, () => _ok({'ip': '192.0.2.${o.id % 256}'}));

_Reply _vpnConfig(_MockState state, MockRequest _, MockOrder o) => _activeOnly(
    state,
    o,
    () => _Reply(
          200,
          text:
              'client\ndev tun\nproto udp\nremote ${o.host} 1194\nauth-user-pass\n',
          headers: const {
            'Content-Type': 'text/plain; charset=UTF-8',
            'Content-Disposition': 'attachment; filename="config.ovpn"',
          },
        ));

_Reply _changeProtocol(_MockState state, MockRequest req, MockOrder o) {
  final to = _bodyOf(req)['protocol'];
  if (to == null) {
    return _invalid({
      'protocol': ['The protocol field is required.'],
    });
  }
  final protocol = Protocol.values.where((p) => p.name == to).firstOrNull;
  if (protocol == null || protocol == o.protocol) {
    return _invalid({
      'protocol': ['The selected protocol is invalid.'],
    });
  }
  if (!state.active(o) ||
      !o.protocols.contains(protocol) ||
      o.protocolChanges >= 2) {
    return _fail(400, 'Protocol change is not available.');
  }
  final changes = {
    'protocol': {'from': o.protocol.name, 'to': protocol.name},
    'port': {'from': o.port, 'to': o.port + 10000},
  };
  o
    ..protocol = protocol
    ..port += 10000
    ..protocolChanges += 1
    ..updatedAt = state.now;
  final id = state.nextId();
  return _ok({
    'data': {
      'id': id,
      'order_id': o.id,
      'changes': changes,
      'created_at': _iso(state.now),
      'updated_at': _iso(state.now),
    },
  }, 201);
}

Map<String, Object?> _recoveryView(_Recovery r) => {
      'id': r.id,
      'order_id': r.orderId,
      'replace_allowed': r.replaceAllowed,
      'state': 'postcheck',
      'precheck': false,
      'reboot': 'success',
      'postcheck': true,
      'replace': null,
      'replace_changes': null,
      // The mock recovers at once: the reboot helps.
      'status': 'success',
      'ticket_id': null,
      'available_in': 0,
      'created_at': _iso(r.at),
      'updated_at': _iso(r.at),
    };

_Reply _recover(_MockState state, MockRequest req, MockOrder o) {
  final allowed = _bodyOf(req)['replace_allowed'];
  if (allowed == null) {
    return _invalid({
      'replace_allowed': ['The replace allowed field is required.'],
    });
  }
  if (allowed is! bool) {
    return _invalid({
      'replace_allowed': ['The replace allowed field must be true or false.'],
    });
  }
  if (o.type != ProxyType.private) {
    return _fail(400, 'Recovery is not supported.');
  }
  if (!state.active(o)) return _fail(400, 'Order is not on sale');
  final r = _Recovery(state.nextId(), o.id, allowed, state.now);
  state.recoveries[r.id] = r;
  return _ok({'data': _recoveryView(r)}, 201);
}

_Reply _recovery(_MockState state, MockRequest _, List<int> params) {
  final r = state.recoveries[params.first];
  return r == null
      ? _notFound('ProxyRecovery')
      : _ok({'data': _recoveryView(r)});
}

_Reply _feedback(_MockState state, MockRequest req, MockOrder o) {
  final body = _bodyOf(req);
  final errors = <String, List<String>>{};
  bool? rating;
  if (body.containsKey('rating')) {
    rating = switch (body['rating']) {
      true || 1 || '1' => true,
      false || 0 || '0' => false,
      _ => null,
    };
    if (rating == null) {
      errors['rating'] = ['The rating field must be true or false.'];
    }
  }
  final review = body['review'];
  if (body.containsKey('review') &&
      (review is! String || review.length < 4 || review.length > 255)) {
    errors['review'] = [
      'The review field must be between 4 and 255 characters.'
    ];
  }
  if (errors.isNotEmpty) return _invalid(errors);
  final existing = state.feedback[o.id];
  final fb = existing ?? _Feedback(state.nextId(), state.now);
  if (rating != null) fb.rating = rating;
  if (review is String) fb.review = review;
  fb.updatedAt = state.now;
  state.feedback[o.id] = fb;
  return _ok({
    'data': {
      'id': fb.id,
      'order_id': o.id,
      'rating': fb.rating,
      'review': fb.review,
      'created_at': _iso(fb.createdAt),
      'updated_at': _iso(fb.updatedAt),
    },
  }, existing == null ? 201 : 200);
}

// ----- account -----

_Reply _payment(_MockState state, MockRequest _, List<int> __) {
  final spent = state.orders.values.fold(0, (n, o) => n + o.price);
  return _ok({
    'data': {
      'payment': {
        'id': _userId,
        'id_user': _userId,
        'spent': spent / 100,
        'income_usd': 0,
        'income_now': 0,
        'created_at': _iso(state.now),
        'updated_at': _iso(state.now),
        'balance': state.balance / 100,
      },
      'bonus': null,
    },
  });
}

_Reply _checkBalance(_MockState state, MockRequest req, List<int> _) {
  final errors = <String, List<String>>{};
  final cents = _price(_qone(req, 'price'), errors);
  final countRaw = _qone(req, 'count');
  final count = countRaw == null ? null : _intIn(countRaw, _range(1, 10));
  if (countRaw == null) {
    errors['count'] = ['The count field is required.'];
  } else if (count == null) {
    errors['count'] = ['The count field must be between 1 and 10.'];
  }
  if (errors.isNotEmpty) return _invalid(errors);
  final total = cents * count!;
  final available = max(state.balance, 0);
  final enough = state.balance >= total;
  final usage = enough ? total : available;
  return _ok({
    'data': {
      'enough': enough,
      'lack': _fromCents(enough ? 0 : total - available),
      'bonus_usage': '0.00',
      'bonus_left': '0.00',
      'bonus_credit': '0.00',
      'balance_usage': _fromCents(usage),
      'balance_left': _fromCents(state.balance - usage),
    },
  });
}

// ----- routing -----

/// Wraps a handler of one order: 404 for an unknown id.
_Handler _withOrder(
        _Reply Function(_MockState state, MockRequest req, MockOrder o) fn) =>
    (state, req, params) {
      final o = state.orders[params.first];
      return o == null ? _notFound() : fn(state, req, o);
    };

_Route _get(String pattern, _Handler handler, {bool public = false}) =>
    _Route(const ['GET'], RegExp('^$pattern\$'), handler, public: public);

_Route _post(String pattern, _Handler handler) =>
    _Route(const ['POST'], RegExp('^$pattern\$'), handler);

_Route _put(String pattern, _Handler handler) =>
    _Route(const ['PUT'], RegExp('^$pattern\$'), handler);

final _routes = <_Route>[
  // Client API
  _get('client/v1/balance',
      (s, _, __) => _ok({'balance': _fromCents(s.balance)})),
  _get('client/v1/filters', _filters),
  _get('client/v1/tariffs', _tariffs),
  _post('client/v1/order', _order),
  _get('client/v1/proxies', _proxies),
  _get(
      r'client/v1/proxies/(\d+)', _withOrder((_, __, o) => _ok(_proxyView(o)))),
  _put(r'client/v1/proxies/(\d+)', _withOrder(_updateProxy)),
  _post(r'client/v1/proxies/(\d+)/rotate-city', _withOrder(_rotateCity)),
  _get(r'client/v1/proxies/(\d+)/fingerprint-profiles',
      _withOrder(_fingerprintProfiles)),
  _put(r'client/v1/proxies/(\d+)/fingerprint', _withOrder(_setFingerprint)),
  _Route(const [
    'GET',
    'POST',
    'PUT'
  ], RegExp(r'^client/v1/rotate$'), _rotateByToken, public: true),

  // api/v1: sale
  _get('v1/sale/catalog', _catalog, public: true),
  _get('v1/sale/countries', _countries, public: true),
  _get('v1/sale/pools', _pools),
  _get('v1/sale/offer', _offer),
  _post('v1/sale/order', _saleOrder),
  _post('v1/sale/batchOrder', _batchOrder),
  _post('v1/sale/order/subscriptions', _subscribe),
  _get('v1/deferred-orders', _deferredOrders),
  _post('v1/deferred-orders', _createDeferredOrder),

  // api/v1: orders
  _get('v1/orders/buyer', _listOrders),
  _put(r'v1/orders/(\d+)', _withOrder(_updateOrder)),
  _post(r'v1/orders/(\d+)/rotate', _withOrder(_rotateOrder)),
  _get(r'v1/orders/(\d+)/credentials', _withOrder(_credentials)),
  _get(r'v1/orders/(\d+)/external-ip', _withOrder(_externalIp)),
  _get(r'v1/orders/(\d+)/vpn-config', _withOrder(_vpnConfig)),
  _post(r'v1/orders/(\d+)/protocol-change', _withOrder(_changeProtocol)),
  _post(r'v1/orders/(\d+)/recover', _withOrder(_recover)),
  _get(r'v1/proxy-recoveries/(\d+)', _recovery),
  _post(r'v1/orders/(\d+)/feedback', _withOrder(_feedback)),

  // api/v1: account
  _get('v1/user/payment', _payment),
  _get('v1/user/payment/check-balance', _checkBalance),
  _get('v1/config/periods', (_, __, ___) => _ok({'data': _periods})),
  _get(
      'v1/config/fee',
      (_, __, ___) => _ok({
            'data': {'percent': _feePercent, 'min': _fromCents(_minPrice)},
          })),
];

/// Default body of a status queued by `failNext` without a body.
Object _defaultBody(int status) {
  const messages = {
    400: 'Bad Request',
    401: 'Unauthenticated.',
    403: 'This action is unauthorized.',
    404: 'Order not found.',
    429: 'Too Many Attempts.',
    456: 'Banned',
    500: 'Server Error',
  };
  if (status == 422) {
    return {
      'message': 'The given data was invalid.',
      'errors': <String, Object>{}
    };
  }
  if (status >= 200 && status < 300) return <String, Object>{};
  return {'message': messages[status] ?? 'Error'};
}
