// Buy a proxy and rotate its IP.
//
// Runs offline against the built-in MockOnlineProxy by default. With
// ONLINEPROXY_KEY set (dart run example/main.dart) it uses the real API — that
// buys a real proxy and spends money.
import 'dart:io';

import 'package:onlineproxy/onlineproxy.dart';

Future<void> main() async {
  final key = Platform.environment['ONLINEPROXY_KEY'];
  final mock = key == null ? MockOnlineProxy(balance: '10.00') : null;
  final client = mock?.client() ?? OnlineProxy(apiKey: key);

  try {
    print('balance: ${(await client.client.balance()).balance} USD');

    const filters = OrderFilter(geoCountry: ['DE']);
    final tariffs = await client.client.tariffs(filters);
    if (tariffs.isEmpty) {
      print('nothing on sale');
      return;
    }
    final proxy = await client.client.order(
      filters: filters,
      period: tariffs.first.period,
      price: tariffs.first.price,
    );
    print('${proxy.protocol}://${proxy.login}:${proxy.password}'
        '@${proxy.host}:${proxy.port}');

    final url = proxy.rotateIpUrl;
    if (url != null) {
      await client.client.rotate(url);
      print('IP rotation queued');
    }
  } on RateLimitException catch (e) {
    print('slow down: retry in ${e.retryAfter ?? 60} s');
  } on ApiException catch (e) {
    print('API error ${e.status}: ${e.message}');
  } on TransportException catch (e) {
    print('network: ${e.message}');
  } finally {
    client.close();
  }
}
