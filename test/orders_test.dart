// `client.orders` through a fake transport with the captures as answers.
import 'dart:convert';

import 'package:onlineproxy/onlineproxy.dart';
import 'package:test/test.dart';

import 'helpers.dart';

const _recovery = {
  'id': 7,
  'order_id': 3122,
  'replace_allowed': false,
  'state': 'new',
  'precheck': null,
  'reboot': null,
  'postcheck': null,
  'replace': null,
  'replace_changes': null,
  'status': null,
  'ticket_id': null,
  'available_in': 0,
  'created_at': '2026-12-07T11:59:44.000000Z',
  'updated_at': '2026-12-07T11:59:44.000000Z',
};

void main() {
  test('list: GET v1/orders/buyer; the paginator is returned whole', () async {
    final page = fixture('get_api_v1_orders_buyer_200');
    final (client, t) = fakeClient([json(page), json(page)]);
    final result = await client.orders.list();
    final order = result.data.single;
    expect([order.id, order.proxy.id, order.proxy.hostname, order.cashback],
        [3122, 17836, null, null]);
    expect(order.debitBonusTransaction, isNull);
    expect(order.rotateIpToken, 'x' * 64);
    expect(result.links.first,
        'https://onlineproxy.io/api/v1/orders/buyer?page=1');
    expect(result.links.next, isNull);
    expect([
      result.meta.currentPage,
      result.meta.from,
      result.meta.to,
      result.meta.perPage,
      result.meta.total,
      result.meta.lastPage
    ], [
      1,
      1,
      1,
      15,
      1,
      1
    ]);
    expect([for (final l in result.meta.links) l.label],
        ['&laquo; Previous', '1', 'Next &raquo;']);
    expect(result.meta.links[1].active, isTrue);
    expect(path(t.calls[0]), 'v1/orders/buyer');
    await client.orders.list(
        from: '2026-12-01T00:00:00Z', to: '2026-12-31T00:00:00Z', page: 2);
    expect(t.calls.map(query), [
      <(String, String)>[],
      [
        ('from', '2026-12-01T00:00:00Z'),
        ('to', '2026-12-31T00:00:00Z'),
        ('page', '2'),
      ],
    ]);
  });

  test('update: PUT v1/orders/{id}; prolongOff sends prolong_period null',
      () async {
    final res = fixture('put_api_v1_orders_order_flow_200');
    final (client, t) = fakeClient([json(res), json(res), json(res)]);
    final order = await client.orders
        .update(3122, rotateIpFreq: 5, rotateCityFreq: 0, prolongPeriod: 7);
    expect(order.id, 3122);
    expect(t.calls[0].method, 'PUT');
    expect(path(t.calls[0]), 'v1/orders/3122');
    expect(body(t.calls[0]),
        {'rotate_ip_freq': 5, 'rotate_city_freq': 0, 'prolong_period': 7});
    await client.orders.update(3122, prolongOff: true);
    expect(body(t.calls[1]), {'prolong_period': null});
    await client.orders.update(3122);
    expect(body(t.calls[2]), <String, Object>{});
    await expectLater(
      client.orders.update(3122, prolongPeriod: 7, prolongOff: true),
      throwsArgumentError,
    );
    expect(t.calls, hasLength(3));
  });

  test('rotate: POST v1/orders/{id}/rotate → rotateIpAvailableIn', () async {
    final (client, t) = fakeClient([
      json(fixture('post_api_v1_orders_order_rotate_flow_202'), status: 202),
    ]);
    expect((await client.orders.rotate(3122)).rotateIpAvailableIn, 60);
    expect(t.last.method, 'POST');
    expect(path(t.last), 'v1/orders/3122/rotate');
  });

  test('credentials: GET v1/orders/{id}/credentials, unwrapped; 404', () async {
    final (client, t) = fakeClient([
      json(fixture('get_api_v1_orders_order_credentials_flow_200')),
      json(fixture('get_api_v1_orders_order_credentials_404'), status: 404),
    ]);
    final c = await client.orders.credentials(3122);
    expect([c.protocol, c.host, c.port, c.login, c.password],
        ['socks5', '192.0.2.10', 28630, 'user123', 'pass123']);
    expect(path(t.calls[0]), 'v1/orders/3122/credentials');
    await expectLater(
        client.orders.credentials(1), throwsA(isA<NotFoundException>()));
  });

  test('externalIp: GET v1/orders/{id}/external-ip', () async {
    final (client, t) = fakeClient([
      json({'ip': '203.0.113.10'}),
    ]);
    expect((await client.orders.externalIp(3122)).ip, '203.0.113.10');
    expect(path(t.last), 'v1/orders/3122/external-ip');
  });

  test('vpnConfig: GET v1/orders/{id}/vpn-config → type, file name and bytes',
      () async {
    final (client, t) = fakeClient([
      raw('client\ndev tun\n', headers: {
        'Content-Type': 'text/plain; charset=UTF-8',
        'Content-Disposition': 'attachment; filename="config.ovpn"',
      }),
    ]);
    final file = await client.orders.vpnConfig(3122);
    expect(path(t.last), 'v1/orders/3122/vpn-config');
    expect(t.last.headers['Accept'], 'application/json');
    expect(file.contentType, 'text/plain');
    expect(file.filename, 'config.ovpn');
    expect(utf8.decode(file.bytes), 'client\ndev tun\n');
  });

  test('vpnConfig: a zip is returned byte for byte; a JSON error maps as usual',
      () async {
    final zip = [0x50, 0x4b, 0x03, 0x04, 0xff, 0x00];
    final (client, _) = fakeClient([
      TransportResponse(200, zip, headers: {
        'Content-Type': 'application/zip',
        'Content-Disposition': 'attachment; filename="ovpn-config.zip"',
      }),
      json(fixture('get_api_v1_orders_order_vpn-config_404'), status: 404),
      raw('no type, no name'),
    ]);
    final file = await client.orders.vpnConfig(1);
    expect(file.contentType, 'application/zip');
    expect(file.filename, 'ovpn-config.zip');
    expect(file.bytes, zip);
    await expectLater(
      client.orders.vpnConfig(2),
      throwsA(isA<NotFoundException>()
          .having((e) => e.message, 'message', 'Order not found.')),
    );
    final bare = await client.orders.vpnConfig(3);
    expect(
        [bare.contentType, bare.filename], ['application/octet-stream', null]);
  });

  test('changeProtocol: POST v1/orders/{id}/protocol-change', () async {
    final (client, t) = fakeClient([
      json({
        'data': {
          'id': 1,
          'order_id': 3122,
          'changes': {
            'protocol': {'from': 'socks5', 'to': 'http'},
            'port': {'from': 1, 'to': 2},
          },
          'created_at': 'x',
          'updated_at': 'x',
        },
      }, status: 201),
    ]);
    final change = await client.orders.changeProtocol(3122, Protocol.http);
    expect([change.id, change.orderId], [1, 3122]);
    expect([change.changes.protocol?.from, change.changes.protocol?.to],
        ['socks5', 'http']);
    expect([change.changes.port?.from, change.changes.port?.to], [1, 2]);
    expect(change.changes.login, isNull);
    expect(path(t.last), 'v1/orders/3122/protocol-change');
    expect(body(t.last), {'protocol': 'http'});
  });

  test('recover: POST v1/orders/{id}/recover', () async {
    final (client, t) = fakeClient([
      json({'data': _recovery}, status: 201),
    ]);
    final r = await client.orders.recover(3122, replaceAllowed: false);
    expect([
      r.id,
      r.orderId,
      r.replaceAllowed,
      r.state,
      r.precheck,
      r.status,
      r.replaceChanges,
      r.availableIn
    ], [
      7,
      3122,
      false,
      'new',
      null,
      null,
      null,
      0
    ]);
    expect(path(t.last), 'v1/orders/3122/recover');
    expect(body(t.last), {'replace_allowed': false});
  });

  test('recovery: GET v1/proxy-recoveries/{id}; replace_changes [] is empty',
      () async {
    final (client, t) = fakeClient([
      json({
        'data': {..._recovery, 'replace_changes': <Object>[]},
      }),
      json({
        'data': {
          ..._recovery,
          'replace_changes': {
            'host': {'from': 'a', 'to': 'b'},
          },
        },
      }),
    ]);
    final r = await client.orders.recovery(7);
    expect(t.calls[0].method, 'GET');
    expect(path(t.calls[0]), 'v1/proxy-recoveries/7');
    expect(r.replaceChanges, isNotNull);
    expect(r.replaceChanges?.host, isNull);
    expect((await client.orders.recovery(7)).replaceChanges?.host?.to, 'b');
  });

  test('feedback: POST v1/orders/{id}/feedback; 422 from the capture',
      () async {
    final (client, t) = fakeClient([
      json({
        'data': {
          'id': 1,
          'order_id': 3122,
          'rating': true,
          'review': 'Works fine',
          'created_at': 'x',
          'updated_at': 'x',
        },
      }, status: 201),
      json(fixture('post_api_v1_orders_order_feedback_flow_422'), status: 422),
    ]);
    final fb =
        await client.orders.feedback(3122, rating: true, review: 'Works fine');
    expect([fb.id, fb.orderId, fb.rating, fb.review],
        [1, 3122, true, 'Works fine']);
    expect(path(t.calls[0]), 'v1/orders/3122/feedback');
    expect(body(t.calls[0]), {'rating': true, 'review': 'Works fine'});
    await expectLater(
      client.orders.feedback(3122),
      throwsA(isA<ValidationException>().having((e) => e.errors, 'errors', {
        'rating': ['The rating field must be true or false.'],
      })),
    );
    expect(body(t.calls[1]), <String, Object>{});
  });
}
