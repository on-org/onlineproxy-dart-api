# onlineproxy

[![pub package](https://img.shields.io/pub/v/onlineproxy.svg)](https://pub.dev/packages/onlineproxy)
[![CI](https://github.com/on-org/onlineproxy-dart-api/actions/workflows/ci.yml/badge.svg)](https://github.com/on-org/onlineproxy-dart-api/actions/workflows/ci.yml)

Typed Dart client for the [OnlineProxy](https://onlineproxy.io) API: buy mobile proxies, manage and rotate them.
Pure Dart on `package:http`: Flutter, CLI, server and web.

```bash
dart pub add onlineproxy
```

```dart
import 'package:onlineproxy/onlineproxy.dart';

Future<void> main() async {
  final client = OnlineProxy(apiKey: 'your-token');

  final balance = await client.client.balance();
  const filters = OrderFilter(geoCountry: ['DE']);
  final tariff = (await client.client.tariffs(filters)).first;
  final proxy = await client.client
      .order(filters: filters, period: tariff.period, price: tariff.price);
  print('balance ${balance.balance} USD, proxy ${proxy.host}:${proxy.port}');
  if (proxy.rotateIpUrl case final url?) await client.client.rotate(url);
  client.close();
}
```

## Testing

`MockOnlineProxy` is a built-in offline fake of the API: test your integration without network, token or money.
More in the [testing guide](https://on-org.github.io/onlineproxy-dart-api/testing).

```dart
import 'package:onlineproxy/onlineproxy.dart';

Future<void> main() async {
  final mock = MockOnlineProxy(balance: '10.00');
  final client = mock.client();

  final proxy = await client.client.order(
      filters: const OrderFilter(geoCountry: ['DE']), period: 1, price: '2.50');
  final url = proxy.rotateIpUrl!;
  await client.client.rotate(url);
  try {
    await client.client.rotate(url); // 120 s cooldown
    throw StateError('expected a cooldown');
  } on RateLimitException catch (e) {
    mock.advanceClock(e.retryAfter!);
  }

  if (!await client.client.rotate(url) || mock.balance() != '7.50') {
    throw StateError('unexpected');
  }
  print('ok: proxy rotated');
}
```

Documentation: **https://on-org.github.io/onlineproxy-dart-api/** · Changes: [CHANGELOG.md](CHANGELOG.md) · License: Apache-2.0
