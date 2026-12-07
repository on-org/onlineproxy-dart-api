---
title: onlineproxy
description: Typed Dart client for the OnlineProxy API — buy mobile proxies, manage and rotate them. Flutter, CLI, server and web.
---

## Install

Dart 3.0 or newer, or any Flutter 3.10+ app. Pure Dart: the only dependency is `package:http`, so it runs on every platform, the web included.

::code-group
```bash [dart]
dart pub add onlineproxy
```

```bash [flutter]
flutter pub add onlineproxy
```
::

## Quick start

Check the balance, pick a tariff, buy a proxy, rotate its IP.

```dart
import 'package:onlineproxy/onlineproxy.dart';

Future<void> main() async {
  final client = OnlineProxy(apiKey: 'your-token');

  final balance = await client.client.balance();
  print('balance: ${balance.balance} USD');

  const filters = OrderFilter(geoCountry: ['DE'], type: [ProxyType.private]);
  final tariffs = await client.client.tariffs(filters);
  if (tariffs.isEmpty) throw StateError('nothing on sale');

  // The price must be the current tariff price; the balance is charged.
  final proxy = await client.client.order(
      filters: filters, period: tariffs.first.period, price: tariffs.first.price);
  print('${proxy.protocol}://${proxy.login}:${proxy.password}@${proxy.host}:${proxy.port}');

  if (proxy.rotateIpUrl case final url?) await client.client.rotate(url);
  client.close();
}
```

## Client options

```dart
import 'package:onlineproxy/onlineproxy.dart';

final client = OnlineProxy(
  apiKey: 'your-token',
  lang: 'en',
  timeout: const Duration(seconds: 15),
);
```

| Option | Type | Default | Description |
|---|---|---|---|
| `apiKey` | `String?` | — | API token (`<id>\|<secret>`), sent as `Authorization: Bearer <apiKey>`, never in the URL. Not needed for `client.rotate`, `sale.catalog`, `sale.countries`. |
| `baseUrl` | `String` | `https://onlineproxy.io/api/` | API root; the client appends `client/v1/…` or `v1/…`. Trailing slash optional. |
| `lang` | `String?` | — | Language of server messages (`lang` query parameter), e.g. `en`, `ru`. Unset: the account language. |
| `timeout` | `Duration` | 30 s | Per-request timeout. |
| `transport` | `OnlineProxyTransport?` | `HttpTransport()` | Transport: an `HttpTransport` over your own `http.Client` (proxy, custom TLS, retries), [`MockOnlineProxy`](/testing), or a fake in tests. |

Every request sends `Accept: application/json` and `User-Agent: onlineproxy-dart-api/<version>`.

`client.close()` closes the default `http.Client`. A transport you pass in stays open: close it yourself.

```dart
import 'package:http/http.dart' as http;
import 'package:onlineproxy/onlineproxy.dart';

final http.Client httpClient = http.Client();
final client = OnlineProxy(apiKey: 'your-token', transport: HttpTransport(httpClient));
```

Sections: [`client.client`](/client) (Client API: buy one proxy, manage, rotate), [`client.sale`](/sale) (catalog, pools, batch and deferred purchases), [`client.orders`](/orders) (bought orders), [`client.account`](/account) (balances, config). Offline testing: [MockOnlineProxy](/testing).

Results are typed classes with camelCase fields (`rotate_ip_url` → `rotateIpUrl`). Money is a decimal `String` (`"2.50"`) — never a `double` — except `account.payment()` amounts and `account.fee().percent`, which the server sends as numbers; dates are ISO-8601 strings; enum-like values the server sends (`protocol`, `type`, `status`) are strings. The `{data: …}` wrapper of the `v1` API is removed, except for the paginated `orders.list()`. The lists of `client.filters()` are always lists (the server may send objects with numeric keys).

Inputs: filters are `ProxyFilter(geoCountry:, geoRegion:, geoCity:, geoOperator:, type:, protocol:)` (lists; empty = any; `type` a list of `ProxyType`, `protocol` of `Protocol`), `OrderFilter` adds `cityRotation` for purchases, `OfferFilter` has a single required `type`. Path ids must be positive (`ArgumentError` otherwise, nothing is sent).

## Error handling

Every exception extends the sealed `OnlineProxyException` (`message`). Branch on the class or `status`, never on `message`: it is localized.

| Class | When | Fields |
|---|---|---|
| `ApiException` | Any error answer: 400 business refusals, 500, and HTTP 200 `{"error": "…"}` (billing errors of `sale.orderMany`, `sale.batchOrder`, `account.checkBalance`). | `status`, `message`, `errors`, `body` |
| `AuthException` | 401 (missing or wrong token, API access disabled, IP not allowed) or 403 (another account's resource). Subclass of `ApiException`. | as `ApiException` |
| `BannedException` | 456: the account is banned. Subclass of `ApiException`. | as `ApiException` |
| `NotFoundException` | 404: unknown id. Subclass of `ApiException`. | as `ApiException` |
| `ValidationException` | 422; `errors` maps a field path (`filters.type`) to messages. Subclass of `ApiException`. | as `ApiException` |
| `RateLimitException` | 429: rate limit (60/min Client API, 120/min `v1`) or a per-proxy cooldown. Subclass of `ApiException`. | `retryAfter` (seconds, `null` without `Retry-After`) |
| `TransportException` | Network error, request timeout, or a body that is not JSON. | `status` (`null` without a response), `body` (first 500 chars) |

```dart
import 'package:onlineproxy/onlineproxy.dart';

Future<void> rotate(OnlineProxy client) async {
  try {
    await client.orders.rotate(3122);
  } on RateLimitException catch (e) {
    print('retry in ${e.retryAfter ?? 60} s');
  } on ValidationException catch (e) {
    print(e.errors);
  } on TransportException catch (e) {
    print('network ${e.status} ${e.body}');
  }
}
```
