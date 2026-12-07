// `client.client` (Client API) through a fake transport with the captures as
// answers.
import 'package:onlineproxy/onlineproxy.dart';
import 'package:test/test.dart';

import 'helpers.dart';

final _proxy = fixtureMap('get_api_client_v1_proxies_order_flow_200');

void main() {
  test('balance: GET client/v1/balance, money stays a string', () async {
    final (client, t) =
        fakeClient([json(fixture('get_api_client_v1_balance_200'))]);
    expect((await client.client.balance()).balance, '97.50');
    expect(t.last.method, 'GET');
    expect(path(t.last), 'client/v1/balance');
  });

  test(
      'filters: lists sent as objects with numeric keys become lists, in order',
      () async {
    final (client, t) =
        fakeClient([json(fixture('get_api_client_v1_filters_200'))]);
    final filters = await client.client.filters(const ProxyFilter(
      geoCountry: ['US', 'DE'],
      type: [ProxyType.private],
    ));
    expect(path(t.last), 'client/v1/filters');
    expect(query(t.last), [
      ('geo_country[]', 'US'),
      ('geo_country[]', 'DE'),
      ('type[]', 'private'),
    ]);
    expect(filters.geoCountry, ['US', 'DE', 'GB']);
    expect(filters.geoRegion, ['New York', 'Land Berlin', 'England']);
    expect([for (final c in filters.geoCity) '${c.geoCity}/${c.geoCountry}'],
        ['New York/US', 'Berlin/DE', 'London/GB']);
    expect([
      for (final o in filters.geoOperator) '${o.geoOperator}/${o.geoCountry}'
    ], [
      'Verizon/US',
      'Telekom/DE',
      'EE/GB'
    ]);
    expect(filters.type, ['private', 'shared']);
    expect(filters.protocol, ['http', 'socks5']);
  });

  test('filters: plain lists and null items stay as they are', () async {
    final (client, t) = fakeClient([
      json({
        'geo_country': ['RU', null],
        'geo_region': <Object>[],
        'geo_city': <Object>[],
        'geo_operator': <Object>[],
        'type': ['shared'],
        'protocol': ['http'],
      }),
    ]);
    final filters = await client.client.filters();
    expect(filters.geoCountry, ['RU', null]);
    expect(filters.geoRegion, isEmpty);
    expect(filters.geoCity, isEmpty);
    expect(filters.type, ['shared']);
    expect(query(t.last), isEmpty);
  });

  test('tariffs: GET client/v1/tariffs with filters', () async {
    final (client, t) =
        fakeClient([json(fixture('get_api_client_v1_tariffs_200'))]);
    final tariffs = await client.client.tariffs(const ProxyFilter(
      geoCountry: ['UA'],
      protocol: [Protocol.http, Protocol.socks5],
    ));
    expect([tariffs[1].period, tariffs[1].price], [7, '3.25']);
    expect(query(t.last), [
      ('geo_country[]', 'UA'),
      ('protocol[]', 'http'),
      ('protocol[]', 'socks5'),
    ]);
  });

  test('order: POST client/v1/order with a JSON body; empty filters omitted',
      () async {
    final (client, t) = fakeClient([
      json(_proxy, status: 201),
      json(_proxy, status: 201),
    ]);
    final proxy = await client.client.order(
      filters: const OrderFilter(
        geoCountry: ['DE'],
        type: [ProxyType.private],
        cityRotation: false,
      ),
      period: 1,
      price: '2.50',
    );
    expect(proxy.id, 3122);
    expect(proxy.login, 'user123');
    expect(proxy.protocol, 'socks5');
    expect(proxy.port, 28630);
    expect(proxy.private, isTrue);
    expect(proxy.rotateIpUrl, _proxy['rotate_ip_url']);
    expect(proxy.rotateIpFreqOptions, isNull);
    expect(proxy.startAt, '2026-12-07T11:59:44.000000Z');
    final call = t.calls[0];
    expect(call.method, 'POST');
    expect(path(call), 'client/v1/order');
    expect(call.headers['Content-Type'], 'application/json');
    expect(body(call), {
      'filters': {
        'geo_country': ['DE'],
        'type': ['private'],
        'city_rotation': false,
      },
      'period': 1,
      'price': '2.50',
    });
    await client.client.order(period: 7, price: '12.00');
    expect(body(t.calls[1]), {'period': 7, 'price': '12.00'});
  });

  test('proxies: GET client/v1/proxies, expired as 1/0, omitted when unset',
      () async {
    final (client, t) = fakeClient([
      json(fixture('get_api_client_v1_proxies_flow_200')),
      json(fixture('get_api_client_v1_proxies_200')),
      json(<Object>[]),
    ]);
    final list = await client.client.proxies();
    expect(list.first.id, 3122);
    expect(list.first.rotateIpFreqOptions, isNull);
    expect(list.first.private, isTrue);
    expect(await client.client.proxies(expired: true), isEmpty);
    await client.client.proxies(expired: false);
    expect(t.calls.map(query), [
      <(String, String)>[],
      [('expired', '1')],
      [('expired', '0')],
    ]);
  });

  test('proxy: GET client/v1/proxies/{id}; 404 → NotFoundException', () async {
    final (client, t) = fakeClient([
      json(_proxy),
      json(fixture('get_api_client_v1_proxies_order_404'), status: 404),
    ]);
    expect((await client.client.proxy(3122)).geoCity, 'Berlin');
    expect(path(t.calls[0]), 'client/v1/proxies/3122');
    await expectLater(
      client.client.proxy(1),
      throwsA(isA<NotFoundException>()
          .having((e) => e.message, 'message', 'Order not found.')),
    );
  });

  test('updateProxy: PUT client/v1/proxies/{id}; 422 carries errors', () async {
    final (client, t) = fakeClient([
      json(fixture('put_api_client_v1_proxies_order_flow_200')),
      json(fixture('put_api_client_v1_proxies_order_flow_422'), status: 422),
    ]);
    expect(
      (await client.client
              .updateProxy(3122, rotateIpFreq: 0, rotateCityFreq: 2))
          .id,
      3122,
    );
    expect(t.calls[0].method, 'PUT');
    expect(body(t.calls[0]), {'rotate_ip_freq': 0, 'rotate_city_freq': 2});
    await expectLater(
      client.client.updateProxy(3122, rotateIpFreq: 61),
      throwsA(isA<ValidationException>().having((e) => e.errors, 'errors', {
        'rotate_ip_freq': ['The rotate ip freq must not be greater than 60.'],
      })),
    );
    expect(body(t.calls[1]), {'rotate_ip_freq': 61});
  });

  test('rotateCity: POST client/v1/proxies/{id}/rotate-city → true', () async {
    final (client, t) = fakeClient([
      json({'message': 'Proxy server within the city will be changed soon.'},
          status: 202),
    ]);
    expect(await client.client.rotateCity(3122), isTrue);
    expect(t.last.method, 'POST');
    expect(path(t.last), 'client/v1/proxies/3122/rotate-city');
    expect(t.last.body, isNull);
  });

  test('fingerprintProfiles: GET …/fingerprint-profiles; a shared proxy is 400',
      () async {
    final (client, t) = fakeClient([
      json({
        'profiles': ['Windows 7', 'Linux'],
        'current': null,
      }),
      json(
          fixture(
              'get_api_client_v1_proxies_order_fingerprint-profiles_flow_400'),
          status: 400),
    ]);
    final profiles = await client.client.fingerprintProfiles(5);
    expect(profiles.profiles, ['Windows 7', 'Linux']);
    expect(profiles.current, isNull);
    expect(path(t.calls[0]), 'client/v1/proxies/5/fingerprint-profiles');
    await expectLater(client.client.fingerprintProfiles(5),
        throwsA(apiError(400, "Provider doesn't support fingerprint.")));
  });

  test('setFingerprint: PUT …/fingerprint with the value or null', () async {
    final (client, t) = fakeClient([empty(204), empty(204)]);
    expect(await client.client.setFingerprint(5, 'Linux'), isTrue);
    expect(await client.client.setFingerprint(5, null), isTrue);
    expect([
      for (final c in t.calls) [c.method, path(c), body(c)],
    ], [
      [
        'PUT',
        'client/v1/proxies/5/fingerprint',
        {'fingerprint': 'Linux'},
      ],
      [
        'PUT',
        'client/v1/proxies/5/fingerprint',
        {'fingerprint': null},
      ],
    ]);
  });

  test(
      'rotate: GET client/v1/rotate?token= without a bearer token; '
      'accepts rotate_ip_url', () async {
    final token = 'x' * 64;
    final (client, t) = fakeClient([
      json(fixture('get_api_client_v1_rotate_flow_202'), status: 202),
      json(fixture('get_api_client_v1_rotate_flow_202'), status: 202),
      json(fixture('get_api_client_v1_rotate_anon_422'), status: 422),
    ]);
    expect(await client.client.rotate(token), isTrue);
    expect(
        await client.client.rotate(_proxy['rotate_ip_url']! as String), isTrue);
    for (final call in t.calls) {
      expect(call.method, 'GET');
      expect(path(call), 'client/v1/rotate');
      expect(query(call), [('token', token)]);
      expect(call.headers.containsKey('Authorization'), isFalse);
    }
    await expectLater(
      client.client.rotate(''),
      throwsA(
          isA<ValidationException>().having((e) => e.status, 'status', 422)),
    );
    expect(query(t.calls[2]), isEmpty);
  });
}
