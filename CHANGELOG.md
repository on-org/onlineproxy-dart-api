# Changelog

## 1.0.0

First release. A port of the `onlinesim` Dart package to the OnlineProxy API; same public surface and semantics as `onlineproxy-js-api` 2.0.0.

### Added

- `OnlineProxy` client: `OnlineProxy(apiKey:, baseUrl:, lang:, timeout:, transport:)` with four sections: `client.client` (Client API), `client.sale`, `client.orders`, `client.account`. The token is sent as `Authorization: Bearer <token>`, never in the URL; every request sends `Accept: application/json` and `User-Agent: onlineproxy-dart-api/<version>`. Pure Dart on `package:http` (Flutter, CLI, server, web); the transport is an injectable `OnlineProxyTransport` (`HttpTransport` wraps any `http.Client`).
- `client`: `balance`, `filters`, `tariffs`, `order`, `proxies`, `proxy`, `updateProxy`, `rotateCity`, `fingerprintProfiles`, `setFingerprint`, `rotate` (by token or `rotate_ip_url`, no bearer token).
- `sale`: `catalog`, `countries`, `pools`, `offer`, `orderMany`, `batchOrder`, `subscribe`, `deferredOrders`, `createDeferredOrder`.
- `orders`: `list` (`Page<BuyerOrder>`), `update`, `rotate`, `credentials`, `externalIp`, `vpnConfig` (content type, file name, bytes), `changeProtocol`, `recover`, `recovery`, `feedback`.
- `account`: `payment`, `checkBalance`, `periods`, `fee`.
- Typed models with camelCase fields; money stays a decimal string (`"2.50"`), dates ISO-8601 strings; the lists of `client.filters()` that arrive as objects with numeric keys become lists; `{data: …}` wrappers are removed (except the paginated `orders.list()`).
- Typed inputs: `ProxyFilter`, `OrderFilter` (`cityRotation`), `OfferFilter`, enums `ProxyType`, `Protocol`.
- Sealed exceptions by HTTP status: `OnlineProxyException` → `ApiException` (`status`, `message`, `errors`, `body`; also HTTP 200 `{"error"}` billing answers) → `AuthException` (401/403), `BannedException` (456), `NotFoundException` (404), `ValidationException` (422), `RateLimitException` (429, `retryAfter`); `TransportException` (`status`, `body`) for network errors, timeouts and non-JSON bodies.
- `MockOnlineProxy`: an in-process fake of the API for testing integrations offline — no network, token or money; balance, offers, orders, cooldowns on an injected clock (`advanceClock`), `failNext`, `failNextTransport`, request log. `mock.client()` returns a normal `OnlineProxy` wired to it; `mock.transport` is the transport itself.
- Documentation site: https://on-org.github.io/onlineproxy-dart-api/
