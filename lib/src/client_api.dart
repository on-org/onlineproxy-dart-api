import 'client.dart';
import 'json.dart';
import 'models/client.dart';
import 'models/filters.dart';

/// Client API (`client/v1`): `client.client`.
final class ClientApi {
  /// Internal: the client builds its sections.
  ClientApi(this._request);

  final RequestFn _request;

  /// Account balance in USD.
  Future<Balance> balance() async =>
      Balance.fromJson(asMap(await _request('GET', 'client/v1/balance')));

  /// Filter values of proxies available for purchase under [filter]. Lists
  /// are normalized to lists, in order.
  Future<AvailableFilters> filters([ProxyFilter? filter]) async =>
      AvailableFilters.fromJson(asMap(await _request(
        'GET',
        'client/v1/filters',
        query: filterWire(filter),
      )));

  /// Periods available under [filter] with their current minimum price. `[]`
  /// when nothing is available.
  Future<List<Tariff>> tariffs([ProxyFilter? filter]) async => objects(
        await _request('GET', 'client/v1/tariffs', query: filterWire(filter)),
        Tariff.fromJson,
      );

  /// Buys one proxy and charges the balance. [price] must equal the current
  /// tariff price for [period] and the same [filters]. Not idempotent.
  /// `ApiException` 400 when nothing matches, the price differs, or the
  /// balance is low.
  Future<Proxy> order({
    OrderFilter? filters,
    required int period,
    required String price,
  }) async {
    final wire = filterWire(filters);
    return Proxy.fromJson(asMap(await _request(
      'POST',
      'client/v1/order',
      body: {
        if (wire.isNotEmpty) 'filters': wire,
        'period': period,
        'price': price,
      },
    )));
  }

  /// Your active proxies, or with [expired] `true` the finished ones. No
  /// pagination, no guaranteed order.
  Future<List<Proxy>> proxies({bool? expired}) async => objects(
        await _request('GET', 'client/v1/proxies', query: {'expired': expired}),
        Proxy.fromJson,
      );

  /// One proxy, in any state.
  Future<Proxy> proxy(int id) async => Proxy.fromJson(
      asMap(await _request('GET', 'client/v1/proxies/${pathId(id)}')));

  /// Changes the automatic IP / city rotation frequency; `0` disables it.
  /// Returns the updated proxy.
  Future<Proxy> updateProxy(
    int id, {
    int? rotateIpFreq,
    int? rotateCityFreq,
  }) async =>
      Proxy.fromJson(asMap(await _request(
        'PUT',
        'client/v1/proxies/${pathId(id)}',
        body: {
          if (rotateIpFreq != null) 'rotate_ip_freq': rotateIpFreq,
          if (rotateCityFreq != null) 'rotate_city_freq': rotateCityFreq,
        },
      )));

  /// Queues a change of the proxy server within the city (once per 180 s
  /// per proxy). `true` means queued.
  Future<bool> rotateCity(int id) async {
    await _request('POST', 'client/v1/proxies/${pathId(id)}/rotate-city');
    return true;
  }

  /// TCP-fingerprint profiles of a private proxy and the current one.
  Future<FingerprintProfiles> fingerprintProfiles(int id) async =>
      FingerprintProfiles.fromJson(asMap(await _request(
          'GET', 'client/v1/proxies/${pathId(id)}/fingerprint-profiles')));

  /// Sets the TCP-fingerprint profile (one of
  /// [FingerprintProfiles.profiles]), or resets it with `null`.
  Future<bool> setFingerprint(int id, String? value) async {
    await _request('PUT', 'client/v1/proxies/${pathId(id)}/fingerprint',
        body: {'fingerprint': value});
    return true;
  }

  /// Queues an IP rotation by the proxy's rotation token, once per 120 s per
  /// proxy. Pass the `token` of [Proxy.rotateIpUrl] or the whole URL. Sends
  /// no bearer token. `true` means queued.
  Future<bool> rotate(String tokenOrUrl) async {
    final token =
        RegExp(r'^https?://', caseSensitive: false).hasMatch(tokenOrUrl)
            ? Uri.parse(tokenOrUrl).queryParameters['token'] ?? ''
            : tokenOrUrl;
    await _request('GET', 'client/v1/rotate',
        query: {'token': token}, auth: false);
    return true;
  }
}
