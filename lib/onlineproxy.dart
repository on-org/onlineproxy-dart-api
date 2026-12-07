/// Typed client for the OnlineProxy API: buy mobile proxies, manage and
/// rotate them, and [MockOnlineProxy], an offline fake of the API for tests.
///
/// ```dart
/// import 'package:onlineproxy/onlineproxy.dart';
///
/// final client = OnlineProxy(apiKey: 'your-token');
/// final tariffs = await client.client.tariffs(const ProxyFilter(geoCountry: ['DE']));
/// final proxy = await client.client.order(period: tariffs.first.period, price: tariffs.first.price);
/// ```
library;

export 'src/account.dart';
export 'src/client.dart'
    show
        DownloadFn,
        OnlineProxy,
        RequestFn,
        defaultBaseUrl,
        defaultTimeout,
        packageVersion;
export 'src/client_api.dart';
export 'src/errors.dart';
export 'src/mock/mock.dart';
export 'src/models/account.dart';
export 'src/models/client.dart';
export 'src/models/filters.dart' hide filterWire, offerFilterWire;
export 'src/models/orders.dart';
export 'src/models/sale.dart';
export 'src/orders.dart';
export 'src/sale.dart';
export 'src/transport.dart';
