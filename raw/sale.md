# Sale

> Catalog, pools, purchases, batch orders, stock subscriptions and deferred orders — client.sale.

The sale part of the cabinet API (`https://onlineproxy.io/api/v1`). Prices are grouped into pools: one per period, country, type and price. Buy at a pool `price` exactly.

`OrderFilter`: `OrderFilter(geoCountry:, geoRegion:, geoCity:, geoOperator:, type:, protocol:, cityRotation:)` — lists (empty = any) plus a `bool?`. The server echoes stored filters as `SaleFilters` (`geoCountry`, …, `cityRotation`, every field present).

All methods except `catalog` and `countries` need a token and can raise `AuthException`, `BannedException`, `RateLimitException` (120 requests per minute) and `TransportException`.

## catalog

Public price overview per country. No token needed.

```dart
Future<List<CatalogItem>> catalog()
```

`CatalogItem`: `country`, `types` (`CatalogTypePrice`: `type`, `price?` — `shared`, then `private`), `periods` (`CatalogPeriod`: `period` 1, 7 or 30, `types`). `price` is `null` when not in stock.

```dart
final catalog = await client.sale.catalog();
```

## countries

Country codes enabled for the catalog, sorted. No token needed. Not the list of countries in stock.

```dart
Future<List<String>> countries()
```

```dart
final codes = await client.sale.countries(); // ['AD', 'AE', …]
```

## pools

Sale pools with the stock at each price.

```dart
Future<List<Pool>> pools({ProxyFilter? filter, int? period, bool? cityRotation})
```

`period`: 1, 7, 14 or 30; `cityRotation: true` — only offers with city rotation. `Pool`: `filters` (`geoCountry`, `type`), `count`, `price`, `period`.

```dart
final pools = await client.sale
    .pools(filter: const ProxyFilter(geoCountry: ['DE']), period: 7);
```

Errors: `ValidationException`.

## offer

What `count` purchases of a pool would get. Here `filters.type` is a single value.

```dart
Future<Offer> offer({required OfferFilter filters, required int period, required String price, required int count})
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
        OfferFilter
      </code>
    </td>
    
    <td>
      <code>
        OrderFilter
      </code>
      
       fields with a required single <code>
        type: ProxyType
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
      Days: 1, 7, 14 or 30.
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
      A pool price.
    </td>
  </tr>
  
  <tr>
    <td>
      <code>
        count
      </code>
    </td>
    
    <td>
      <code>
        int
      </code>
    </td>
    
    <td>
      1–10.
    </td>
  </tr>
</tbody>
</table>

`Offer`: `geoCity`, `geoOperator`, `rotate?` (`configurable`, `freq?`), `network` (`3g`, `4g`, `5g`), `vpn`, `fingerprintSupported`.

```dart
final offer = await client.sale.offer(
  filters: const OfferFilter(type: ProxyType.shared, geoCountry: ['US']),
  period: 7,
  price: '5.00',
  count: 2,
);
```

Errors: `ApiException` 400 `No proxies available to order` (no pool at this price or not enough stock), `ValidationException`.

## orderMany

Buys one proxy from a pool and debits the balance (bonus balance first, up to 30 % of the price). Synchronous: returns the created order.

```dart
Future<Order> orderMany({OrderFilter? filters, required int period, required String price, int? proxyId, String? referrerShopId})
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
      Pool filters.
    </td>
  </tr>
  
  <tr>
    <td>
      <code>
        period
      </code>
      
      , <code>
        price
      </code>
    </td>
    
    <td>
      <code>
        int
      </code>
      
      , <code>
        String
      </code>
    </td>
    
    <td>
      The pool's period and exact price.
    </td>
  </tr>
  
  <tr>
    <td>
      <code>
        proxyId
      </code>
      
      , <code>
        referrerShopId
      </code>
    </td>
    
    <td>
      <code>
        int?
      </code>
      
      , <code>
        String?
      </code>
    </td>
    
    <td>
      Showcase purchase of a seller's proxy: both together.
    </td>
  </tr>
</tbody>
</table>

```dart
final order = await client.sale.orderMany(
    filters: const OrderFilter(geoCountry: ['DE']), period: 1, price: '2.50');
```

Errors: `ApiException` 400 `Insufficient funds.` / `No proxies available to order`, `ApiException` with `status` 200 for a billing error (`Payment not found!`), `ValidationException`.

## batchOrder

Queues the purchase of 2–10 proxies from one pool. A background job buys them; the created orders carry `batchOrderId`.

```dart
Future<BatchOrder> batchOrder({OrderFilter? filters, required int period, required String price, required int count})
```

`BatchOrder`: `id`, `userId`, `filters`, `period`, `price`, `count`, `status`, `createdAt`, `updatedAt`; `status` is `new` in this answer.

```dart
final batch = await client.sale.batchOrder(
    filters: const OrderFilter(geoCountry: ['US']), period: 7, price: '5.00', count: 3);
```

Errors: `ApiException` 400 `Insufficient funds.` / `No proxies available to order`, `ApiException` status 200 (billing), `ValidationException`.

## subscribe

E-mail notification once matching proxies are in stock.

```dart
Future<Subscription> subscribe({OrderFilter? filters, int? period, required String email})
```

An identical open subscription is returned unchanged. `Subscription`: `id`, `userId`, `email`, `filters`, `period?`, `checkAt?`, `satisfiedAt?`, `createdAt`, `updatedAt`.

```dart
final sub = await client.sale.subscribe(
    filters: const OrderFilter(geoCountry: ['FR']), email: 'me@example.com');
```

Errors: `ApiException` 400 `Proxy in stock` (buy instead), `RateLimitException` with `retryAfter` `null` at 25 subscriptions, `ValidationException`.

## deferredOrders

Your deferred orders, not paginated.

```dart
Future<List<DeferredOrder>> deferredOrders({String? status, bool? recent})
```

`recent: true` — only those updated within 30 minutes. `status`: `new`, `pending`, `success`, `missing`, `low_balance`, `failed`, `expired`.

```dart
final pending = await client.sale.deferredOrders(status: 'pending');
```

## createDeferredOrder

Saves a purchase to run after a balance top-up that references its id. No balance check, no debit now.

```dart
Future<DeferredOrder> createDeferredOrder({OrderFilter? filters, required int period, required String price, int? proxyId, String? referrerShopId})
```

`DeferredOrder`: `id`, `userId`, `paymentOrderId?`, `shopUserId?`, `proxyId?`, `filters`, `period`, `price`, `status`, `orderId?`, `createdAt`, `updatedAt`.

```dart
final deferred = await client.sale.createDeferredOrder(
    filters: const OrderFilter(geoCountry: ['DE']), period: 30, price: '40.00');
```

Errors: `ApiException` 400 `No proxies available to order` (no pool at this price), `ValidationException`.
