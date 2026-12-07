# Orders

> Bought orders — list, settings, rotation, credentials, VPN config, protocol change, recovery, feedback — client.orders.

An order is a bought proxy; its `id` is the proxy `id` of the [Client API](/client).

`Order`: `id`, `proxyId`, `userId`, `login`, `password`, `protocol`, `host`, `port`, `ipVersion`, `private`, `geoCountry`, `geoRegion?`, `geoCity?`, `geoOperator?`, `rotateIpToken?`, `rotateIpFreq`, `ipRotatedAt?`, `cityRotation`, `rotateCityFreq`, `cityRotatedAt?`, `credentialsChangedAt?`, `credentialsChangeSeenAt?`, `fingerprint?`, `price`, `fee`, `income`, `bonus?`, `prolongPeriod?`, `prolongStatus?`, `prolongOrderId?`, `period`, `batchOrderId?`, `stopAt`, `createdAt?`, `updatedAt?`. Money fields are decimal strings.

All methods can raise `AuthException` (401, or 403 for another account's order), `NotFoundException`, `BannedException`, `RateLimitException` and `TransportException`.

## list

Your orders, newest first, 15 per page.

```dart
Future<Page<BuyerOrder>> list({String? from, String? to, int? page})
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
        from
      </code>
      
      , <code>
        to
      </code>
    </td>
    
    <td>
      <code>
        String?
      </code>
    </td>
    
    <td>
      Creation time bounds, inclusive. Prefer ISO-8601 with an offset: a value without one is read as UTC+3.
    </td>
  </tr>
  
  <tr>
    <td>
      <code>
        page
      </code>
    </td>
    
    <td>
      <code>
        int?
      </code>
    </td>
    
    <td>
      From 1.
    </td>
  </tr>
</tbody>
</table>

`Page<T>`: `data` (`List<T>`), `links` (`first`, `last`, `prev?`, `next?`), `meta` (`currentPage`, `from?`, `lastPage`, `links`, `path`, `perPage`, `to?`, `total`). `BuyerOrder` is `Order` plus `proxy` (`id`, `hostname?`), `cashback?`, `debitBonusTransaction?`, `creditBonusTransaction?`.

```dart
final page = await client.orders.list(page: 1);
print('${page.meta.total} orders');
```

## update

Changes rotation intervals and auto-renewal; omitted fields keep their values.

```dart
Future<Order> update(int id, {int? rotateIpFreq, int? rotateCityFreq, int? prolongPeriod, bool prolongOff = false})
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
      Minutes, 0–60; <code>
        0
      </code>
      
       — off.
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
      
      ; <code>
        0
      </code>
      
       — off.
    </td>
  </tr>
  
  <tr>
    <td>
      <code>
        prolongPeriod
      </code>
    </td>
    
    <td>
      <code>
        int?
      </code>
    </td>
    
    <td>
      Auto-renewal period, days.
    </td>
  </tr>
  
  <tr>
    <td>
      <code>
        prolongOff
      </code>
    </td>
    
    <td>
      <code>
        bool
      </code>
    </td>
    
    <td>
      <code>
        true
      </code>
      
       turns auto-renewal off (sends <code>
        prolong_period: null
      </code>
      
      ). Not together with <code>
        prolongPeriod
      </code>
      
       (<code>
        ArgumentError
      </code>
      
      ).
    </td>
  </tr>
</tbody>
</table>

```dart
final order = await client.orders.update(id, prolongPeriod: 30);
await client.orders.update(id, prolongOff: true);
```

Errors: `ValidationException` (`The selected renewal period is not available.`, `Renewal is not available.`), `ApiException` 400 `Proxy expired.`.

## rotate

Queues an IP rotation. Once per 60 s per order.

```dart
Future<OrderRotation> rotate(int id)
```

```dart
final rotation = await client.orders.rotate(id);
print('next rotation in ${rotation.rotateIpAvailableIn} s');
```

Errors: `RateLimitException` (cooldown), `ApiException` 400 (no IP rotation, or not active).

## credentials

Current connection settings of an active order. 10 requests per minute per user.

```dart
Future<Credentials> credentials(int id)
```

`Credentials`: `protocol` (`http` or `socks5`), `host`, `port`, `login`, `password`.

```dart
final c = await client.orders.credentials(id);
print('${c.protocol}://${c.login}:${c.password}@${c.host}:${c.port}');
```

Errors: `ApiException` 400 `Order is not on sale`.

## externalIp

The IP address seen through the proxy. Can take about 10 s.

```dart
Future<ExternalIp> externalIp(int id)
```

```dart
final ip = (await client.orders.externalIp(id)).ip;
```

Errors: `ApiException` 400 (not active, IP not determined).

## vpnConfig

Downloads the OpenVPN configuration of an active order whose provider supports it.

```dart
Future<VpnConfig> vpnConfig(int id)
```

`VpnConfig`: `contentType` (`text/plain` for a `config.ovpn`, or `application/zip`, depending on the provider), `filename?`, `bytes` (`Uint8List`).

```dart
import 'dart:io';

final file = await client.orders.vpnConfig(id);
await File(file.filename ?? 'config.ovpn').writeAsBytes(file.bytes);
```

Errors: `ApiException` 400 (not active, no VPN), `ApiException` 500 (invalid provider answer).

## changeProtocol

Switches the proxy to another protocol, at most twice per order. Credentials or even the proxy may change: apply the `to` values.

```dart
Future<ProtocolChange> changeProtocol(int id, Protocol protocol)
```

`ProtocolChange`: `id`, `orderId`, `changes`, `createdAt`, `updatedAt`. `Changes`: `protocol?`, `login?`, `password?`, `host?`, `port?`, `proxyId?`, each a `Change` (`from`, `to`) or `null` when unchanged.

```dart
final change = await client.orders.changeProtocol(id, Protocol.socks5);
print('new port: ${change.changes.port?.to}');
```

Errors: `ApiException` 400 `Protocol change is not available.`, `RateLimitException` (a change in progress, `retryAfter` `null`), `ValidationException`.

## recover

Queues a recovery of a non-working private proxy: health check, reboot, check again and, with `replaceAllowed`, a replacement.

```dart
Future<ProxyRecovery> recover(int id, {required bool replaceAllowed})
```

`ProxyRecovery`: `id`, `orderId`, `replaceAllowed`, `state`, `precheck?`, `reboot?`, `postcheck?`, `replace?`, `replaceChanges?`, `status?`, `ticketId?`, `availableIn`, `createdAt?`, `updatedAt?`. `status` is `null` while in progress.

```dart
final recovery = await client.orders.recover(id, replaceAllowed: false);
```

Errors: `ApiException` 400 `Recovery is not supported.` / `Order is not on sale`, `RateLimitException` (the previous recovery is not finished, or the reboot interval).

## recovery

A recovery; poll it until `status` is not `null`.

```dart
Future<ProxyRecovery> recovery(int recoveryId)
```

```dart
final status = (await client.orders.recovery(7)).status;
```

Errors: `NotFoundException` `ProxyRecovery not found.`.

## feedback

Creates the order feedback, or updates it; omitted fields keep their values.

```dart
Future<Feedback> feedback(int id, {bool? rating, String? review})
```

`Feedback`: `id`, `orderId`, `rating?`, `review?`, `createdAt`, `updatedAt`. `review` is 4–255 characters.

```dart
await client.orders.feedback(id, rating: true, review: 'Stable and fast');
```

Errors: `ValidationException`.
