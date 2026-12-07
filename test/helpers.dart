import 'dart:convert';
import 'dart:io';

import 'package:onlineproxy/onlineproxy.dart';
import 'package:test/test.dart';

/// A canned JSON answer.
TransportResponse json(
  Object? body, {
  int status = 200,
  Map<String, String> headers = const {},
}) =>
    TransportResponse.text(status, jsonEncode(body), headers: headers);

/// A canned non-JSON answer.
TransportResponse raw(
  String body, {
  int status = 200,
  Map<String, String> headers = const {},
}) =>
    TransportResponse.text(status, body, headers: headers);

/// A canned answer without a body.
TransportResponse empty(int status) => TransportResponse(status, const []);

/// A capture from `spec/captures/` (sanitized real answers), copied to
/// `test/fixtures/`.
Object? fixture(String name) =>
    jsonDecode(File('test/fixtures/$name.json').readAsStringSync());

/// [fixture] as a map.
Map<String, Object?> fixtureMap(String name) =>
    (fixture(name)! as Map).cast<String, Object?>();

/// Transport that answers [replies] in order (a [TransportResponse], or any
/// other object to throw) and records every request.
final class FakeTransport implements OnlineProxyTransport {
  FakeTransport(List<Object> replies) : _queue = [...replies];

  final List<Object> _queue;

  /// Requests received, in order.
  final List<TransportRequest> calls = [];

  /// The only request made; fails when there were more or none.
  TransportRequest get last {
    expect(calls, hasLength(1), reason: 'expected exactly one request');
    return calls.single;
  }

  @override
  Future<TransportResponse> send(TransportRequest request) async {
    calls.add(request);
    if (_queue.isEmpty) fail('unexpected request ${request.url}');
    final reply = _queue.removeAt(0);
    if (reply is TransportResponse) return reply;
    throw reply;
  }
}

/// Client on a [FakeTransport] answering [replies].
(OnlineProxy, FakeTransport) fakeClient(
  List<Object> replies, {
  String? apiKey = 'test-key',
  String baseUrl = 'https://api.test/api/',
  String? lang,
}) {
  final transport = FakeTransport(replies);
  final client = OnlineProxy(
    apiKey: apiKey,
    baseUrl: baseUrl,
    lang: lang,
    transport: transport,
  );
  return (client, transport);
}

/// Query of a request as `(key, value)` pairs in order (repeated keys stay).
List<(String, String)> query(TransportRequest call) => [
      if (call.url.hasQuery)
        for (final part in call.url.query.split('&'))
          (
            Uri.decodeQueryComponent(part.split('=').first),
            Uri.decodeQueryComponent(part.split('=').skip(1).join('=')),
          ),
    ];

/// Path of a request relative to the fake base `https://api.test/api/`.
String path(TransportRequest call) =>
    call.url.path.replaceFirst(RegExp('^/api/'), '');

/// Decoded JSON body of a request, `null` without one.
Object? body(TransportRequest call) {
  final text = call.body;
  return text == null ? null : jsonDecode(text);
}

/// An [ApiException] with [status] (and [message], when given).
Matcher apiError(int status, [String? message]) {
  var m = isA<ApiException>().having((e) => e.status, 'status', status);
  if (message != null) m = m.having((e) => e.message, 'message', message);
  return m;
}
