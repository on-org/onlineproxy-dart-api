import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

/// One HTTP request the client sends.
final class TransportRequest {
  /// Creates a request.
  const TransportRequest({
    required this.method,
    required this.url,
    required this.headers,
    this.body,
  });

  /// `GET`, `POST` or `PUT`.
  final String method;

  /// Full URL with the query string.
  final Uri url;

  /// Request headers (`Accept`, `User-Agent`, `Authorization`,
  /// `Content-Type`).
  final Map<String, String> headers;

  /// JSON body; `null` when the request has none.
  final String? body;
}

/// The HTTP answer a transport returns: status, headers and body bytes.
final class TransportResponse {
  /// Creates a response. Header names are matched case-insensitively.
  TransportResponse(
    this.status,
    List<int> bytes, {
    Map<String, String> headers = const {},
  })  : bytes = bytes is Uint8List ? bytes : Uint8List.fromList(bytes),
        headers = {
          for (final MapEntry(:key, :value) in headers.entries)
            key.toLowerCase(): value,
        };

  /// A response with a UTF-8 text [body].
  factory TransportResponse.text(
    int status,
    String body, {
    Map<String, String> headers = const {},
  }) =>
      TransportResponse(status, utf8.encode(body), headers: headers);

  /// HTTP status code.
  final int status;

  /// Response headers, lowercase names.
  final Map<String, String> headers;

  /// Body bytes.
  final Uint8List bytes;

  /// Body decoded as UTF-8 (malformed bytes are replaced).
  String get text => utf8.decode(bytes, allowMalformed: true);
}

/// What the client needs from HTTP: send one request, return the answer.
///
/// The default is [HttpTransport] (`package:http`, works on every platform
/// including the web). Implement it to route requests elsewhere, or use
/// `MockOnlineProxy`, which is a transport answering in-process. Throw
/// anything on a network failure: the client turns it into a
/// `TransportException`.
abstract interface class OnlineProxyTransport {
  /// Sends [request] and returns the answer, whatever its HTTP status.
  Future<TransportResponse> send(TransportRequest request);
}

/// [OnlineProxyTransport] over a `package:http` [http.Client].
final class HttpTransport implements OnlineProxyTransport {
  /// Wraps [client]; a new `http.Client()` when omitted. Pass an `IOClient`
  /// (proxy, custom TLS) or any other `http.Client` implementation.
  HttpTransport([http.Client? client]) : _client = client ?? http.Client();

  final http.Client _client;

  @override
  Future<TransportResponse> send(TransportRequest request) async {
    final req = http.Request(request.method, request.url)
      ..headers.addAll(request.headers);
    final body = request.body;
    if (body != null) req.bodyBytes = utf8.encode(body);
    final res = await http.Response.fromStream(await _client.send(req));
    return TransportResponse(
      res.statusCode,
      res.bodyBytes,
      headers: res.headers,
    );
  }

  /// Closes the underlying `http.Client`.
  void close() => _client.close();
}
