import 'client.dart';
import 'json.dart';
import 'models/filters.dart';
import 'models/orders.dart';

/// Bought orders (`v1/orders`, `v1/proxy-recoveries`): `client.orders`.
final class OrdersApi {
  /// Internal: the client builds its sections.
  OrdersApi(this._request, this._download);

  final RequestFn _request;
  final DownloadFn _download;

  /// `data` of a `{data: …}` answer.
  Future<Map<String, Object?>> _data(
    String method,
    String path, {
    Object? body,
  }) async =>
      asMap(asMap(await _request(method, path, body: body))['data']);

  /// Your orders, newest first, 15 per page. [from]/[to] filter by creation
  /// time (inclusive); prefer ISO-8601 with an offset (none = UTC+3).
  Future<Page<BuyerOrder>> list({String? from, String? to, int? page}) async =>
      Page.fromJson(
        asMap(await _request('GET', 'v1/orders/buyer',
            query: {'from': from, 'to': to, 'page': page})),
        BuyerOrder.fromJson,
      );

  /// Changes rotation intervals and auto-renewal; omitted fields keep their
  /// values. [prolongPeriod] sets the auto-renewal period (days);
  /// [prolongOff] `true` turns auto-renewal off (sends `prolong_period:
  /// null`).
  Future<Order> update(
    int id, {
    int? rotateIpFreq,
    int? rotateCityFreq,
    int? prolongPeriod,
    bool prolongOff = false,
  }) async {
    if (prolongOff && prolongPeriod != null) {
      throw ArgumentError('prolongPeriod and prolongOff are exclusive');
    }
    return Order.fromJson(await _data('PUT', 'v1/orders/${pathId(id)}', body: {
      if (rotateIpFreq != null) 'rotate_ip_freq': rotateIpFreq,
      if (rotateCityFreq != null) 'rotate_city_freq': rotateCityFreq,
      if (prolongPeriod != null || prolongOff) 'prolong_period': prolongPeriod,
    }));
  }

  /// Queues an IP rotation (once per 60 s per order).
  Future<OrderRotation> rotate(int id) async => OrderRotation.fromJson(
      asMap(await _request('POST', 'v1/orders/${pathId(id)}/rotate')));

  /// Current connection settings of an active order (10 requests per minute
  /// per user).
  Future<Credentials> credentials(int id) async => Credentials.fromJson(
      await _data('GET', 'v1/orders/${pathId(id)}/credentials'));

  /// The IP address seen through the proxy (can take ~10 s).
  Future<ExternalIp> externalIp(int id) async => ExternalIp.fromJson(
      asMap(await _request('GET', 'v1/orders/${pathId(id)}/external-ip')));

  /// Downloads the OpenVPN configuration: `.ovpn` (`text/plain`) or a zip,
  /// depending on the provider.
  Future<VpnConfig> vpnConfig(int id) =>
      _download('v1/orders/${pathId(id)}/vpn-config');

  /// Switches the proxy to another [protocol] (at most twice per order).
  /// Apply the `to` values of [ProtocolChange.changes].
  Future<ProtocolChange> changeProtocol(int id, Protocol protocol) async =>
      ProtocolChange.fromJson(await _data(
          'POST', 'v1/orders/${pathId(id)}/protocol-change',
          body: {'protocol': protocol.name}));

  /// Queues a recovery of a non-working private proxy. Poll it with
  /// [recovery].
  Future<ProxyRecovery> recover(int id, {required bool replaceAllowed}) async =>
      ProxyRecovery.fromJson(await _data(
          'POST', 'v1/orders/${pathId(id)}/recover',
          body: {'replace_allowed': replaceAllowed}));

  /// A recovery; poll until [ProxyRecovery.status] is not `null`.
  Future<ProxyRecovery> recovery(int recoveryId) async =>
      ProxyRecovery.fromJson(
          await _data('GET', 'v1/proxy-recoveries/${pathId(recoveryId)}'));

  /// Creates the order feedback, or updates it (omitted fields keep their
  /// values). [review]: 4–255 characters.
  Future<Feedback> feedback(int id, {bool? rating, String? review}) async =>
      Feedback.fromJson(
          await _data('POST', 'v1/orders/${pathId(id)}/feedback', body: {
        if (rating != null) 'rating': rating,
        if (review != null) 'review': review,
      }));
}
