import 'dart:async';
import 'dart:convert';

import 'account.dart';
import 'client_api.dart';
import 'errors.dart';
import 'models/orders.dart' show VpnConfig;
import 'orders.dart';
import 'sale.dart';
import 'transport.dart';

/// Default API root; the client appends `client/v1/…` or `v1/…`.
const defaultBaseUrl = 'https://onlineproxy.io/api/';

/// Default per-request timeout.
const defaultTimeout = Duration(seconds: 30);

/// Package version, sent in `User-Agent: onlineproxy-dart-api/<version>`.
const packageVersion = '1.0.0';

const _bodyExcerpt = 500;

/// The one request function the sections call. [path] is relative to the
/// base URL (`client/v1/balance`, `v1/sale/pools`). Query values that are
/// `null`, empty strings or empty lists are omitted, booleans become `1`/`0`,
/// lists `key[]=a&key[]=b`, maps `key[sub]=v`. A non-null [body] is sent as
/// JSON. [auth] `false` sends no bearer token.
///
/// Returns the parsed JSON body (`null` for 204).
typedef RequestFn = Future<Object?> Function(
  String method,
  String path, {
  Map<String, Object?> query,
  Object? body,
  bool auth,
});

/// Same as [RequestFn] for a file answer (`vpn-config`).
typedef DownloadFn = Future<VpnConfig> Function(String path);

/// OnlineProxy API client.
///
/// ```dart
/// final client = OnlineProxy(apiKey: 'your-token');
/// final balance = await client.client.balance();
/// ```
final class OnlineProxy {
  /// Creates a client.
  ///
  /// [apiKey] (`<id>|<secret>`) is sent as `Authorization: Bearer <apiKey>`
  /// (not needed for `client.rotate`, `sale.catalog`, `sale.countries`).
  /// [baseUrl] is the API root; the trailing slash is optional. [lang] is the
  /// language of server messages, sent only when set. [timeout] applies to
  /// each request. [transport] defaults to an [HttpTransport] owned (and
  /// closed by [close]) by this client.
  OnlineProxy({
    String? apiKey,
    String baseUrl = defaultBaseUrl,
    String? lang,
    Duration timeout = defaultTimeout,
    OnlineProxyTransport? transport,
  })  : _apiKey = apiKey == null || apiKey.isEmpty ? null : apiKey,
        _baseUri = Uri.parse(baseUrl.endsWith('/') ? baseUrl : '$baseUrl/'),
        _lang = lang == null || lang.isEmpty ? null : lang,
        _timeout = timeout,
        _transport = transport ?? HttpTransport(),
        _ownsTransport = transport == null;

  final String? _apiKey;
  final Uri _baseUri;
  final String? _lang;
  final Duration _timeout;
  final OnlineProxyTransport _transport;
  final bool _ownsTransport;

  /// Client API (`client/v1`): balance, tariffs, buying one proxy, managing
  /// proxies, rotation.
  late final ClientApi client = ClientApi(_json);

  /// Catalog and purchases (`v1/sale`, `v1/deferred-orders`).
  late final SaleApi sale = SaleApi(_json);

  /// Bought orders (`v1/orders`, `v1/proxy-recoveries`).
  late final OrdersApi orders = OrdersApi(_json, _download);

  /// Balances and configuration (`v1/user`, `v1/config`).
  late final AccountApi account = AccountApi(_json);

  /// Releases the default transport. A transport passed to the constructor
  /// stays open: its owner closes it.
  void close() {
    final transport = _transport;
    if (_ownsTransport && transport is HttpTransport) transport.close();
  }

  Future<Object?> _json(
    String method,
    String path, {
    Map<String, Object?> query = const {},
    Object? body,
    bool auth = true,
  }) async {
    final response = await _send(method, path, query, body, auth);
    final status = response.status;
    if (status == 204) return null;
    final data = _parse(response);
    if (status < 200 || status >= 300) throw _toApiError(response, data);
    // Billing quirk: HTTP 200 {"error": "Payment not found!"}.
    if (data is Map &&
        data['error'] is String &&
        data.keys.every((k) => k == 'error' || k == 'message')) {
      throw ApiException(status, data['error'] as String,
          body: data.cast<String, Object?>());
    }
    return data;
  }

  Future<VpnConfig> _download(String path) async {
    final response = await _send('GET', path, const {}, null, true);
    if (response.status < 200 || response.status >= 300) {
      throw _toApiError(response, _parse(response));
    }
    final disposition = response.headers['content-disposition'] ?? '';
    final filename = _filename.firstMatch(disposition)?.group(1);
    final type = response.headers['content-type'] ?? 'application/octet-stream';
    return VpnConfig(
      contentType: type.split(';').first.trim(),
      filename: filename,
      bytes: response.bytes,
    );
  }

  Future<TransportResponse> _send(
    String method,
    String path,
    Map<String, Object?> query,
    Object? body,
    bool auth,
  ) async {
    final pairs = <(String, String)>[];
    for (final MapEntry(:key, :value) in {...query, 'lang': _lang}.entries) {
      _encodeQuery(key, value, pairs);
    }
    final url = _baseUri.resolve(path);
    final request = TransportRequest(
      method: method,
      url: pairs.isEmpty
          ? url
          : url.replace(
              query: pairs
                  .map((p) =>
                      '${Uri.encodeQueryComponent(p.$1)}=${Uri.encodeQueryComponent(p.$2)}')
                  .join('&'),
            ),
      headers: {
        'Accept': 'application/json',
        'User-Agent': 'onlineproxy-dart-api/$packageVersion',
        if (auth && _apiKey != null) 'Authorization': 'Bearer $_apiKey',
        if (body != null) 'Content-Type': 'application/json',
      },
      body: body == null ? null : jsonEncode(body),
    );
    try {
      return await _transport.send(request).timeout(_timeout);
    } on TimeoutException {
      throw TransportException(
        'Request timed out after ${_timeout.inMilliseconds} ms',
      );
    } on OnlineProxyException {
      rethrow;
    } catch (error) {
      throw TransportException('Network error: $error');
    }
  }
}

final _filename =
    RegExp(r'''filename\*?=(?:UTF-8'')?"?([^";]+)"?''', caseSensitive: false);

Object? _parse(TransportResponse response) {
  final text = response.text;
  try {
    return jsonDecode(text);
  } on FormatException {
    throw TransportException(
      'HTTP ${response.status}: response is not JSON',
      status: response.status,
      body: text.length > _bodyExcerpt ? text.substring(0, _bodyExcerpt) : text,
    );
  }
}

/// Non-2xx JSON answer → the exception of its status.
ApiException _toApiError(TransportResponse response, Object? data) {
  final status = response.status;
  final body =
      data is Map ? data.cast<String, Object?>() : const <String, Object?>{};
  final raw = body['message'];
  final message = raw is String && raw.isNotEmpty ? raw : _reason(status);
  final errors = <String, List<String>>{
    if (body['errors'] case final Map<Object?, Object?> map)
      for (final MapEntry(:key, :value) in map.entries)
        '$key': [
          if (value is List) ...value.map((v) => '$v') else '$value',
        ],
  };
  return switch (status) {
    401 || 403 => AuthException(status, message, errors: errors, body: data),
    456 => BannedException(status, message, errors: errors, body: data),
    404 => NotFoundException(status, message, errors: errors, body: data),
    422 => ValidationException(status, message, errors: errors, body: data),
    429 => RateLimitException(
        status,
        message,
        errors: errors,
        body: data,
        retryAfter: _retryAfter(response.headers['retry-after']),
      ),
    _ => ApiException(status, message, errors: errors, body: data),
  };
}

int? _retryAfter(String? header) {
  final value = header?.trim();
  return value != null && RegExp(r'^\d+$').hasMatch(value)
      ? int.parse(value)
      : null;
}

const _reasons = {
  400: 'Bad Request',
  401: 'Unauthorized',
  403: 'Forbidden',
  404: 'Not Found',
  422: 'Unprocessable Entity',
  429: 'Too Many Requests',
  456: 'Banned',
  500: 'Internal Server Error',
  502: 'Bad Gateway',
  503: 'Service Unavailable',
};

String _reason(int status) => _reasons[status] ?? 'HTTP $status';

/// Appends `key=value` pairs: booleans `1`/`0`, lists `key[]`, maps
/// `key[sub]`; `null`, `''` and empty lists are omitted.
void _encodeQuery(String key, Object? value, List<(String, String)> out) {
  switch (value) {
    case null || '':
      return;
    case final bool b:
      out.add((key, b ? '1' : '0'));
    case final Iterable<Object?> list:
      for (final item in list) {
        if (item != null) out.add(('$key[]', '$item'));
      }
    case final Map<Object?, Object?> map:
      for (final MapEntry(key: sub, :value) in map.entries) {
        _encodeQuery('$key[$sub]', value, out);
      }
    default:
      out.add((key, '$value'));
  }
}

/// A path id: a positive integer, else [ArgumentError] (never sent).
int pathId(int value) {
  if (value < 1) {
    throw ArgumentError.value(value, 'id', 'Expected a positive integer id');
  }
  return value;
}
