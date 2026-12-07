// `client.sale` through a fake transport with the captures as answers.
import 'package:onlineproxy/onlineproxy.dart';
import 'package:test/test.dart';

import 'helpers.dart';

final _order = fixtureMap('put_api_v1_orders_order_flow_200')['data'];
const _saleFilters = {
  'geo_country': ['DE'],
  'geo_region': <String>[],
  'geo_city': <String>[],
  'geo_operator': <String>[],
  'type': ['private'],
  'protocol': <String>[],
  'city_rotation': false,
};

void main() {
  test('catalog: GET v1/sale/catalog without a bearer token; no data wrapper',
      () async {
    final (client, t) =
        fakeClient([json(fixture('get_api_v1_sale_catalog_anon_200'))]);
    final catalog = await client.sale.catalog();
    expect([for (final c in catalog) c.country], ['UA', 'US', 'DE']);
    expect([for (final p in catalog.first.periods) p.period], [1, 7, 30]);
    expect([for (final p in catalog.first.types) '${p.type}=${p.price}'],
        ['shared=0.54', 'private=1.80']);
    expect(catalog.first.periods[1].types.last.price, '10.00');
    expect(path(t.last), 'v1/sale/catalog');
    expect(t.last.headers.containsKey('Authorization'), isFalse);
  });

  test('countries: GET v1/sale/countries without a token, unwrapped', () async {
    final (client, t) =
        fakeClient([json(fixture('get_api_v1_sale_countries_anon_200'))]);
    expect(await client.sale.countries(), ['AD', 'AE', 'AF']);
    expect(path(t.last), 'v1/sale/countries');
    expect(t.last.headers.containsKey('Authorization'), isFalse);
  });

  test('pools: GET v1/sale/pools with filters, period and city_rotation',
      () async {
    final (client, t) =
        fakeClient([json(fixture('get_api_v1_sale_pools_200'))]);
    final pools = await client.sale.pools(
      filter: const ProxyFilter(type: [ProxyType.shared, ProxyType.private]),
      period: 1,
      cityRotation: true,
    );
    final pool = pools[2];
    expect([
      pool.filters.geoCountry,
      pool.filters.type,
      pool.count,
      pool.price,
      pool.period
    ], [
      'US',
      'private',
      2,
      '4.00',
      1
    ]);
    expect(t.last.headers['Authorization'], 'Bearer test-key');
    expect(query(t.last), [
      ('type[]', 'shared'),
      ('type[]', 'private'),
      ('period', '1'),
      ('city_rotation', '1'),
    ]);
  });

  test('offer: GET v1/sale/offer, filters nested, type single', () async {
    final (client, t) =
        fakeClient([json(fixture('get_api_v1_sale_offer_200'))]);
    final offer = await client.sale.offer(
      filters: const OfferFilter(type: ProxyType.shared, geoCity: ['Kyiv']),
      period: 7,
      price: '3.25',
      count: 1,
    );
    expect(offer.geoCity, ['Kyiv']);
    expect(offer.geoOperator, ['Kyivstar']);
    expect(offer.rotate?.configurable, isFalse);
    expect(offer.rotate?.freq, [3]);
    expect(offer.network, ['3g', '4g', '5g']);
    expect(offer.vpn, isFalse);
    expect(offer.fingerprintSupported, isFalse);
    expect(path(t.last), 'v1/sale/offer');
    expect(query(t.last), [
      ('filters[geo_city][]', 'Kyiv'),
      ('filters[type]', 'shared'),
      ('period', '7'),
      ('price', '3.25'),
      ('count', '1'),
    ]);
  });

  test('orderMany: POST v1/sale/order, unwrapped Order (201)', () async {
    final (client, t) = fakeClient([
      json({'data': _order}, status: 201),
      json({'data': _order}, status: 201),
    ]);
    final order = await client.sale.orderMany(
      filters: const OrderFilter(geoCountry: ['DE']),
      period: 1,
      price: '2.50',
    );
    expect([
      order.id,
      order.proxyId,
      order.price,
      order.fee,
      order.income,
      order.bonus,
      order.ipVersion,
      order.geoRegion,
      order.prolongPeriod
    ], [
      3122,
      17836,
      '2.50',
      '0.75',
      '1.75',
      '0.50',
      'IPv4',
      'Land Berlin',
      null
    ]);
    expect(t.calls[0].method, 'POST');
    expect(path(t.calls[0]), 'v1/sale/order');
    expect(body(t.calls[0]), {
      'filters': {
        'geo_country': ['DE'],
      },
      'period': 1,
      'price': '2.50',
    });
    await client.sale.orderMany(
      period: 7,
      price: '1.00',
      proxyId: 9,
      referrerShopId: 'shop1',
      filters: const OrderFilter(type: [ProxyType.private]),
    );
    expect(body(t.calls[1]), {
      'filters': {
        'type': ['private'],
      },
      'period': 7,
      'price': '1.00',
      'proxy_id': 9,
      'referrer_shop_id': 'shop1',
    });
  });

  test('batchOrder: POST v1/sale/batchOrder', () async {
    final (client, t) = fakeClient([
      json({
        'data': {
          'id': 4,
          'user_id': 1,
          'filters': _saleFilters,
          'period': 7,
          'price': '12.00',
          'count': 3,
          'status': 'new',
          'created_at': 'x',
          'updated_at': 'x',
        },
      }, status: 201),
    ]);
    final batch = await client.sale.batchOrder(
      filters: const OrderFilter(geoCountry: ['DE']),
      period: 7,
      price: '12.00',
      count: 3,
    );
    expect([batch.id, batch.count, batch.status, batch.price],
        [4, 3, 'new', '12.00']);
    expect(batch.filters.geoCountry, ['DE']);
    expect(batch.filters.type, ['private']);
    expect(batch.filters.cityRotation, isFalse);
    expect(path(t.last), 'v1/sale/batchOrder');
    expect(body(t.last), {
      'filters': {
        'geo_country': ['DE'],
      },
      'period': 7,
      'price': '12.00',
      'count': 3,
    });
  });

  test('subscribe: POST v1/sale/order/subscriptions', () async {
    final (client, t) = fakeClient([
      json({
        'data': {
          'id': 2,
          'user_id': 1,
          'email': 'me@example.com',
          'filters': _saleFilters,
          'period': null,
          'check_at': null,
          'satisfied_at': null,
          'created_at': 'x',
          'updated_at': 'x',
        },
      }, status: 201),
    ]);
    final sub = await client.sale.subscribe(
      filters: const OrderFilter(geoCountry: ['DE']),
      email: 'me@example.com',
    );
    expect([sub.id, sub.email, sub.period, sub.satisfiedAt],
        [2, 'me@example.com', null, null]);
    expect(path(t.last), 'v1/sale/order/subscriptions');
    expect(body(t.last), {
      'filters': {
        'geo_country': ['DE'],
      },
      'email': 'me@example.com',
    });
  });

  test('deferredOrders: GET v1/deferred-orders with status and recent=1',
      () async {
    final (client, t) = fakeClient([
      json(fixture('get_api_v1_deferred-orders_200')),
      json({'data': <Object>[]}),
    ]);
    expect(await client.sale.deferredOrders(), isEmpty);
    await client.sale.deferredOrders(status: 'pending', recent: true);
    expect(path(t.calls[0]), 'v1/deferred-orders');
    expect(t.calls.map(query), [
      <(String, String)>[],
      [('status', 'pending'), ('recent', '1')],
    ]);
  });

  test('createDeferredOrder: POST v1/deferred-orders', () async {
    final (client, t) = fakeClient([
      json({
        'data': {'id': 3, 'status': 'new', 'price': '2.50', 'order_id': null},
      }, status: 201),
    ]);
    final deferred =
        await client.sale.createDeferredOrder(period: 1, price: '2.50');
    expect([deferred.id, deferred.status, deferred.price, deferred.orderId],
        [3, 'new', '2.50', null]);
    expect(t.last.method, 'POST');
    expect(path(t.last), 'v1/deferred-orders');
    expect(body(t.last), {'period': 1, 'price': '2.50'});
  });
}
