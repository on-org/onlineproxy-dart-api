import 'client.dart';
import 'json.dart';
import 'models/filters.dart';
import 'models/orders.dart';
import 'models/sale.dart';

/// Catalog and purchases (`v1/sale`, `v1/deferred-orders`): `client.sale`.
final class SaleApi {
  /// Internal: the client builds its sections.
  SaleApi(this._request);

  final RequestFn _request;

  Future<Map<String, Object?>> _data(
    String method,
    String path, {
    Map<String, Object?> query = const {},
    Object? body,
  }) async =>
      asMap(await _request(method, path, query: query, body: body));

  /// Public price overview per country (no token needed).
  Future<List<CatalogItem>> catalog() async => objects(
        await _request('GET', 'v1/sale/catalog', auth: false),
        CatalogItem.fromJson,
      );

  /// Country codes enabled for the catalog, sorted (no token needed). Not a
  /// list of countries in stock.
  Future<List<String>> countries() async => listOf(
        asMap(await _request('GET', 'v1/sale/countries', auth: false))['data'],
        asString,
      );

  /// Sale pools: one item per period, country, type and price, with the
  /// stock at that price. [period] — days (1, 7, 14, 30); [cityRotation]
  /// `true` — only offers with city rotation.
  Future<List<Pool>> pools({
    ProxyFilter? filter,
    int? period,
    bool? cityRotation,
  }) async =>
      objects(
        (await _data('GET', 'v1/sale/pools', query: {
          ...filterWire(filter),
          'period': period,
          'city_rotation': cityRotation,
        }))['data'],
        Pool.fromJson,
      );

  /// What [count] (1–10) purchases of the pool ([OfferFilter.type],
  /// [period], [price]) would get.
  Future<Offer> offer({
    required OfferFilter filters,
    required int period,
    required String price,
    required int count,
  }) async =>
      Offer.fromJson(await _data('GET', 'v1/sale/offer', query: {
        'filters': offerFilterWire(filters),
        'period': period,
        'price': price,
        'count': count,
      }));

  /// Buys one proxy from the pool with this [period] and [price] (bonus
  /// balance first, then money). Showcase purchase: [proxyId] with
  /// [referrerShopId].
  Future<Order> orderMany({
    OrderFilter? filters,
    required int period,
    required String price,
    int? proxyId,
    String? referrerShopId,
  }) async =>
      Order.fromJson(asMap((await _data('POST', 'v1/sale/order',
          body: _saleBody(
              filters, period, price, proxyId, referrerShopId)))['data']));

  /// Queues the purchase of [count] (2–10) proxies from one pool; a
  /// background job buys them.
  Future<BatchOrder> batchOrder({
    OrderFilter? filters,
    required int period,
    required String price,
    required int count,
  }) async {
    final wire = filterWire(filters);
    final res = await _data('POST', 'v1/sale/batchOrder', body: {
      if (wire.isNotEmpty) 'filters': wire,
      'period': period,
      'price': price,
      'count': count,
    });
    return BatchOrder.fromJson(asMap(res['data']));
  }

  /// E-mail notification once matching proxies are in stock. An identical
  /// open subscription is returned as is. [period] `null` — any period.
  Future<Subscription> subscribe({
    OrderFilter? filters,
    int? period,
    required String email,
  }) async {
    final wire = filterWire(filters);
    final res = await _data('POST', 'v1/sale/order/subscriptions', body: {
      if (wire.isNotEmpty) 'filters': wire,
      if (period != null) 'period': period,
      'email': email,
    });
    return Subscription.fromJson(asMap(res['data']));
  }

  /// Your deferred orders (not paginated). [status]: `new`, `pending`,
  /// `success`, `missing`, `low_balance`, `failed`, `expired`. [recent]
  /// `true` — only those updated within the last 30 minutes.
  Future<List<DeferredOrder>> deferredOrders({
    String? status,
    bool? recent,
  }) async =>
      objects(
        (await _data('GET', 'v1/deferred-orders',
            query: {'status': status, 'recent': recent}))['data'],
        DeferredOrder.fromJson,
      );

  /// Saves a purchase to run after a balance top-up that references it. No
  /// debit now.
  Future<DeferredOrder> createDeferredOrder({
    OrderFilter? filters,
    required int period,
    required String price,
    int? proxyId,
    String? referrerShopId,
  }) async =>
      DeferredOrder.fromJson(asMap((await _data('POST', 'v1/deferred-orders',
          body: _saleBody(
              filters, period, price, proxyId, referrerShopId)))['data']));
}

Map<String, Object> _saleBody(
  OrderFilter? filters,
  int period,
  String price,
  int? proxyId,
  String? referrerShopId,
) {
  final wire = filterWire(filters);
  return {
    if (wire.isNotEmpty) 'filters': wire,
    'period': period,
    'price': price,
    if (proxyId != null) 'proxy_id': proxyId,
    if (referrerShopId != null) 'referrer_shop_id': referrerShopId,
  };
}
