---
title: Testing
description: Test your integration offline with MockOnlineProxy — no network, token or money.
navigation:
  order: 5
---

`MockOnlineProxy` is an in-process fake of the OnlineProxy API that ships with the package. It is an `OnlineProxyTransport` that answers like the real backend — same shapes, same statuses and messages, `Retry-After` on cooldowns — and keeps a balance, offers, orders and their rotation times. Your code talks to a normal `OnlineProxy` client, so nothing in it changes for tests. It is deterministic: ids, logins, ports and rotation tokens come from a counter, and time stands still until you call `advanceClock`.

## Setup

```dart
import 'package:onlineproxy/onlineproxy.dart';

final mock = MockOnlineProxy(balance: '10.00');
final client = mock.client(); // an OnlineProxy wired to the mock
```

```dart
MockOnlineProxy({String apiKey = 'mock-key', String balance = '100.00', List<MockOffer> offers = defaultMockOffers, DateTime? clock})
```

| Option | Default | Description |
|---|---|---|
| `apiKey` | `'mock-key'` | Token the mock accepts. `mock.client()` uses it; `mock.client(apiKey: 'x')` tests a wrong one (401). |
| `balance` | `'100.00'` | Starting balance, USD, a decimal string. |
| `offers` | `defaultMockOffers`: DE private and US shared, see below | What is on sale. |
| `clock` | `2026-01-01T00:00:00Z` | Start of the mock clock; it moves only with `advanceClock`. |

`MockOffer`: `MockOffer({required country, required type, required operator, required city, region, required protocol, required prices, required stock, cityRotation})` — `type` a `ProxyType`, `protocol` a `List<Protocol>`, `prices` a `Map<int, String>` (period → `'2.50'`). Defaults:

| country | type | operator / city | prices (1 / 7 / 30 days) | stock | city rotation |
|---|---|---|---|---|---|
| `DE` | `private` | Vodafone / Berlin | `2.50` / `12.00` / `40.00` | 5 | yes |
| `US` | `shared` | Verizon / New York | `0.90` / `5.00` / `18.00` | 5 | no |

`mock.client(apiKey:, lang:, timeout:)` takes the usual [client options](/#client-options) except the transport. To build the client yourself, pass `mock.transport`; any `baseUrl` works:

```dart
import 'package:onlineproxy/onlineproxy.dart';

final mock = MockOnlineProxy();
final client = OnlineProxy(apiKey: 'mock-key', transport: mock.transport);
```

## A full example

Buy a proxy, rotate its IP, hit the 120-second cooldown, move the clock, rotate again. No sleeping: the cooldown follows the mock clock.

```dart
import 'package:onlineproxy/onlineproxy.dart';
import 'package:test/test.dart';

void main() {
  test('rotates, waits out the cooldown, rotates again', () async {
    final mock = MockOnlineProxy(balance: '10.00');
    final client = mock.client();

    const filters = OrderFilter(geoCountry: ['DE']);
    final tariff = (await client.client.tariffs(filters)).first;
    final proxy = await client.client
        .order(filters: filters, period: tariff.period, price: tariff.price);
    expect(mock.balance(), '7.50');

    final url = proxy.rotateIpUrl!;
    await client.client.rotate(url);
    await expectLater(
      client.client.rotate(url),
      throwsA(isA<RateLimitException>().having((e) => e.retryAfter, 'retryAfter', 120)),
    );

    mock.advanceClock(120);
    expect(await client.client.rotate(url), isTrue);
  });
}
```

## Errors

`failNext(status, body:, path:)` makes the next request (or the next one to `path`, relative to `/api/`) answer that status. Without a body it sends the server's default: `{"message": "Unauthenticated."}` for 401, `Too Many Attempts.` plus `Retry-After: 60` for 429, `Banned` for 456, `{message, errors: {}}` for 422. `failNext(200, body: {'error': 'WARNING_LOW_BALANCE'})` reproduces the billing answer the server sends with HTTP 200. `failNextTransport(status:, path:)` makes the next request fail with a non-JSON body (`TransportException`, default HTTP 502).

```dart
import 'package:onlineproxy/onlineproxy.dart';
import 'package:test/test.dart';

void main() {
  test('maps server failures to typed exceptions', () async {
    final mock = MockOnlineProxy();
    final client = mock.client();

    mock.failNext(456);
    await expectLater(client.client.balance(), throwsA(isA<BannedException>()));

    mock.failNext(200, body: {'error': 'WARNING_LOW_BALANCE'}, path: 'v1/sale/order');
    await expectLater(
      client.sale.orderMany(period: 1, price: '2.50'),
      throwsA(isA<ApiException>()
          .having((e) => e.status, 'status', 200)
          .having((e) => e.message, 'message', 'WARNING_LOW_BALANCE')),
    );

    mock.failNextTransport(status: 503);
    await expectLater(client.client.balance(), throwsA(isA<TransportException>()));

    expect((await client.client.balance()).balance, '100.00'); // one-shot
  });
}
```

The state produces the real errors too: 401 `Unauthenticated.` without a valid token, 404 `Order not found.` for an unknown id, 422 with `errors` for invalid parameters, 400 `No proxies available to order` for a wrong price or no stock, `Low Balance` / `Insufficient funds.` when the balance is short, `Order is not on sale` / `Proxy expired.` for an expired order, 429 with `Retry-After` on the rotation cooldowns (token 120 s, order 60 s, city 180 s).

## Inspecting requests

`mock.requests` lists every request received as `MockRequest`: `method`, `path` (relative to `/api/`), `query` (repeated keys such as `geo_country[]` as a `List<String>`), `headers` (names lowercase), `body`.

```dart
import 'package:onlineproxy/onlineproxy.dart';
import 'package:test/test.dart';

void main() {
  test('sends filters with brackets', () async {
    final mock = MockOnlineProxy();
    await mock.client().client.tariffs(const ProxyFilter(geoCountry: ['DE', 'US']));

    final request = mock.requests.first;
    expect(request.method, 'GET');
    expect(request.path, 'client/v1/tariffs');
    expect(request.query['geo_country[]'], ['DE', 'US']);
    expect(request.headers['authorization'], 'Bearer mock-key');
  });
}
```

## Control API

| Member | Description |
|---|---|
| `client({apiKey, lang, timeout})` | A normal `OnlineProxy` wired to the mock. |
| `transport` | The mock itself, an `OnlineProxyTransport`. |
| `setBalance(amount)` / `balance()` | Set / read the balance, a decimal string; `ArgumentError` for another value. |
| `addOffer(offer)` | Put an offer on sale. |
| `setStock(country, type, n)` | Set the stock of an offer; `StateError` for an unknown one. |
| `advanceClock(seconds)` | Move time forward: cooldowns run down, orders expire. |
| `expire(orderId)` | The order ends now; `StateError` for an unknown one. |
| `failNext(status, {body, path})` | The next request answers that status and body. |
| `failNextTransport({status, path})` | The next request fails with a non-JSON body. |
| `orders()` | Copies of the bought orders (`MockOrder`), for assertions. |
| `requests` | Log of the requests received. |
| `reset()` | Back to the constructor's state (balance, offers, clock). |

```dart
mock.setStock('DE', ProxyType.private, 0);
mock.expire(mock.orders().first.id);
mock.reset();
```

## What the mock does

- **Client API**: `filters` lists the values of offers in stock (`geo_country` arrives as an object with numeric keys when there are more than two countries, as on the server — the client normalizes it); `tariffs` gives the minimum price per period; `order` takes the exact minimum price, charges the balance and lowers the stock; `proxies` splits active and expired by the clock; `updateProxy` validates the frequencies; fingerprints work on private proxies only.
- **Sale**: `catalog`, `countries`, `pools` and `offer` are derived from the offers; `orderMany` buys at an exact pool price; `batchOrder` buys all `count` at once or answers 400; showcase purchases (`proxyId`) are not modelled (422 `The proxy_id is invalid.`); subscriptions and deferred orders are stored (deferred ones stay `new`: nothing links them to a top-up).
- **Orders**: paginated 15 per page with `links`/`meta`; `externalIp` is `192.0.2.<id mod 256>`; `vpnConfig` is a `text/plain` `config.ovpn`; `changeProtocol` switches protocol and port (at most twice); `recover` succeeds at once; `feedback` answers 201, then 200.
- **Account**: `payment` amounts are numbers, bonus `null`; `checkBalance` uses the money balance only; `periods` `[1, 7, 14, 30]`; `fee` 30 % / `0.30`.
- Not imitated: the global rate limits (60/120 per minute), bonuses, reboot intervals of recoveries, another account's resources (403).
