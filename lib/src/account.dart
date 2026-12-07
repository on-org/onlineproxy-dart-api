import 'client.dart';
import 'json.dart';
import 'models/account.dart';

/// Balances and configuration (`v1/user`, `v1/config`): `client.account`.
final class AccountApi {
  /// Internal: the client builds its sections.
  AccountApi(this._request);

  final RequestFn _request;

  Future<Object?> _data(String path,
          [Map<String, Object?> query = const {}]) async =>
      asMap(await _request('GET', path, query: query))['data'];

  /// Money and bonus balances. The money amounts are JSON numbers here.
  Future<Balances> payment() async =>
      Balances.fromJson(asMap(await _data('v1/user/payment')));

  /// Whether the balances cover [count] (1–10) proxies at [price] each, and
  /// how the payment would be split.
  Future<BalanceCheck> checkBalance(String price, int count) async =>
      BalanceCheck.fromJson(asMap(await _data(
          'v1/user/payment/check-balance', {'price': price, 'count': count})));

  /// Rental periods, days (deprecated by the server; prefer `sale.pools`).
  Future<List<int>> periods() async =>
      listOf(await _data('v1/config/periods'), asInt);

  /// Service fee included in catalog prices.
  Future<Fee> fee() async => Fee.fromJson(asMap(await _data('v1/config/fee')));
}
