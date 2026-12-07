---
title: Changelog
description: Release notes of onlineproxy.
navigation:
  order: 6
---

The full history is in [CHANGELOG.md](https://github.com/on-org/onlineproxy-dart-api/blob/main/CHANGELOG.md).

## 1.0.0

First release.

- One client, `OnlineProxy(apiKey: …)`, with four sections: `client.client` (Client API), `client.sale`, `client.orders`, `client.account` — the whole buyer API.
- Typed results with camelCase fields; money stays a decimal `String`.
- Typed exceptions by HTTP status: `ApiException`, `AuthException`, `BannedException`, `NotFoundException`, `ValidationException`, `RateLimitException` (`retryAfter`), `TransportException`.
- Pure Dart on `package:http`: Flutter, CLI, server and web; an injectable `OnlineProxyTransport`.
- `MockOnlineProxy`, an offline fake of the API for your tests — see [Testing](/testing).
