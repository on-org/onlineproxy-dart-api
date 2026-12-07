# Client API

> Balance, tariffs, buying one proxy, managing and rotating proxies — client.client.

The Client API (`https://onlineproxy.io/api/client/v1`) is the minimal integration: check prices, buy one proxy, manage it. A proxy here is the same object as an order in [`client.orders`](/orders): `proxy.id` works there too.

`ProxyFilter`: `ProxyFilter(geoCountry:, geoRegion:, geoCity:, geoOperator:, type: [ProxyType.private], protocol: [Protocol.http])` — lists, empty = any value.

`Proxy`: `id`, `login?`, `password?`, `protocol`, `host`, `port`, `geoCountry`, `geoCity?`, `geoOperator?`, `private`, `rotateIpUrl?`, `rotateIpFreq`, `rotateIpFreqOptions?`, `cityRotation`, `rotateCityFreq`, `startAt`, `stopAt`. `rotateIpUrl` is `null` when the IP cannot be rotated on demand.

All methods can raise `AuthException` (401), `BannedException` (456), `RateLimitException` (429, 60 requests per minute) and `TransportException`.

## balance

Account balance in USD.

```dart
Future<Balance> balance()
```

`Balance.balance` is a decimal string with 2 decimals, negative when below zero.

```dart
final balance = await client.client.balance(); // balance.balance == '97.50'
```

## filters

Filter values of the proxies available for purchase under the given filters.

```dart
Future<AvailableFilters> filters([ProxyFilter? filter])
```

`AvailableFilters`: `geoCountry` (`List<String?>`), `geoRegion` (`List<String?>`), `geoCity` (`FilterCity`: `geoCity`, `geoCountry`), `geoOperator` (`FilterOperator`: `geoOperator`, `geoCountry`), `type`, `protocol`. The server may send any list as an object with numeric keys (`{"0": "RU", "2": "BG"}`); the client always returns lists, in order.

```dart
final filters = await client.client.filters(const ProxyFilter(geoCountry: ['DE']));
print(filters.geoCity.map((c) => c.geoCity));
```

Errors: `ValidationException` for malformed filters.

## tariffs

Purchase periods under the filters with their current minimum price.

```dart
Future<List<Tariff>> tariffs([ProxyFilter? filter])
```

`Tariff`: `period` (days), `price`. `[]` when nothing is available. Pass `period` and `price` unchanged to `order`.

```dart
final tariffs = await client.client
    .tariffs(const ProxyFilter(geoCountry: ['DE'], type: [ProxyType.private]));
```

## order

Buys one proxy and charges the balance. Not idempotent: each call buys a new proxy.

```dart
Future<Proxy> order({OrderFilter? filters, required int period, required String price})
```

<table>
<thead>
  <tr>
    <th>
      Param
    </th>
    
    <th>
      Type
    </th>
    
    <th>
      Description
    </th>
  </tr>
</thead>

<tbody>
  <tr>
    <td>
      <code>
        filters
      </code>
    </td>
    
    <td>
      <code>
        OrderFilter?
      </code>
    </td>
    
    <td>
      <code>
        ProxyFilter
      </code>
      
       plus <code>
        cityRotation
      </code>
      
       (<code>
        true
      </code>
      
       — only proxies with city rotation). Use the same filters as for <code>
        tariffs
      </code>
      
      .
    </td>
  </tr>
  
  <tr>
    <td>
      <code>
        period
      </code>
    </td>
    
    <td>
      <code>
        int
      </code>
    </td>
    
    <td>
      Days, a <code>
        period
      </code>
      
       of <code>
        tariffs()
      </code>
      
      .
    </td>
  </tr>
  
  <tr>
    <td>
      <code>
        price
      </code>
    </td>
    
    <td>
      <code>
        String
      </code>
    </td>
    
    <td>
      Must equal the current <code>
        price
      </code>
      
       of that period for the same filters (higher too is refused).
    </td>
  </tr>
</tbody>
</table>

```dart
final proxy = await client.client.order(
    filters: const OrderFilter(geoCountry: ['DE']), period: 1, price: '2.50');
```

Errors: `ApiException` 400 `No proxies available to order` (nothing matches, or the price is not the current one) or `Low Balance`; `ValidationException` (an invalid period or price).

## proxies

Your proxies, without pagination, in no guaranteed order.

```dart
Future<List<Proxy>> proxies({bool? expired})
```

Default: active proxies. `expired: true`: only finished ones (expired or refunded). Proxies of auto-renewal orders that have not started are in neither list.

```dart
final active = await client.client.proxies();
final finished = await client.client.proxies(expired: true);
```

## proxy

One proxy, in any state.

```dart
Future<Proxy> proxy(int id)
```

```dart
final proxy = await client.client.proxy(id);
```

Errors: `NotFoundException`, `AuthException` 403 (another account's proxy).

## updateProxy

Changes the automatic IP and city rotation frequency. `0` disables it.

```dart
Future<Proxy> updateProxy(int id, {int? rotateIpFreq, int? rotateCityFreq})
```

<table>
<thead>
  <tr>
    <th>
      Param
    </th>
    
    <th>
      Type
    </th>
    
    <th>
      Description
    </th>
  </tr>
</thead>

<tbody>
  <tr>
    <td>
      <code>
        rotateIpFreq
      </code>
    </td>
    
    <td>
      <code>
        int?
      </code>
    </td>
    
    <td>
      Minutes, 0–60. Non-zero needs <code>
        rotateIpUrl
      </code>
      
      .
    </td>
  </tr>
  
  <tr>
    <td>
      <code>
        rotateCityFreq
      </code>
    </td>
    
    <td>
      <code>
        int?
      </code>
    </td>
    
    <td>
      Hours: <code>
        0
      </code>
      
      , <code>
        2
      </code>
      
      , <code>
        8
      </code>
      
      , <code>
        12
      </code>
      
      , <code>
        24
      </code>
      
      . Non-zero needs <code>
        cityRotation
      </code>
      
      .
    </td>
  </tr>
</tbody>
</table>

```dart
final proxy = await client.client.updateProxy(id, rotateIpFreq: 5);
```

Errors: `ValidationException` (out of range, unsupported rotation), `ApiException` 400 `Proxy expired.`, `NotFoundException`.

## rotateCity

Queues a change of the proxy server within the same city. Once per 180 s per proxy.

```dart
Future<bool> rotateCity(int id)
```

```dart
await client.client.rotateCity(id);
```

Errors: `RateLimitException` (cooldown; `retryAfter` holds the seconds left), `ApiException` 400 (no city rotation, or not active).

## fingerprintProfiles

TCP-fingerprint profiles a private proxy supports, and the current one.

```dart
Future<FingerprintProfiles> fingerprintProfiles(int id)
```

`FingerprintProfiles`: `profiles` (`List<String>`), `current` (`String?`, `null` — the provider default).

```dart
final profiles = await client.client.fingerprintProfiles(id);
print('${profiles.current} of ${profiles.profiles}');
```

Errors: `ApiException` 400 `Provider doesn't support fingerprint.` (shared proxy or provider without fingerprints).

## setFingerprint

Sets the TCP-fingerprint profile, or resets it to the provider default with `null`.

```dart
Future<bool> setFingerprint(int id, String? value)
```

```dart
await client.client.setFingerprint(id, 'Windows 7');
await client.client.setFingerprint(id, null);
```

Errors: `ValidationException` (`Invalid fingerprint value.`), `ApiException` 400 (not active, provider error).

## rotate

Queues an IP rotation of the proxy. Once per 120 s per proxy. Authorized by the proxy's rotation token, not by the API token: no `Authorization` header is sent.

```dart
Future<bool> rotate(String tokenOrUrl)
```

Pass the whole `rotateIpUrl` or its `token` value. Anyone with that URL can rotate the IP: keep it secret.

```dart
final proxy = await client.client.proxy(id);
if (proxy.rotateIpUrl case final url?) await client.client.rotate(url);
```

`true` means the rotation is queued, not done. Errors: `RateLimitException` (cooldown), `ApiException` 400 `Proxy expired or doesn't exist.`, `ValidationException` (a missing or malformed token).
