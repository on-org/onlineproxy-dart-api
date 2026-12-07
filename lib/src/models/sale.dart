import '../json.dart';

/// Price of one proxy type in the catalog.
final class CatalogTypePrice {
  /// Parses the JSON object.
  CatalogTypePrice.fromJson(Map<String, Object?> json)
      : type = asString(json['type']) ?? '',
        price = asString(json['price']);

  /// `shared` or `private`.
  final String type;

  /// USD (`"2.50"`); `null` — not in stock.
  final String? price;
}

/// Catalog prices of one period.
final class CatalogPeriod {
  /// Parses the JSON object.
  CatalogPeriod.fromJson(Map<String, Object?> json)
      : period = asInt(json['period']) ?? 0,
        types = objects(json['types'], CatalogTypePrice.fromJson);

  /// Days: 1, 7 or 30.
  final int period;

  /// `shared`, then `private`.
  final List<CatalogTypePrice> types;
}

/// Public price overview of one country (`sale.catalog()`).
final class CatalogItem {
  /// Parses the JSON object.
  CatalogItem.fromJson(Map<String, Object?> json)
      : country = asString(json['country']) ?? '',
        types = objects(json['types'], CatalogTypePrice.fromJson),
        periods = objects(json['periods'], CatalogPeriod.fromJson);

  /// ISO 3166-1 alpha-2.
  final String country;

  /// Minimum price per type over all periods: `shared`, then `private`.
  final List<CatalogTypePrice> types;

  /// Periods 1, 7, 30 in this order.
  final List<CatalogPeriod> periods;
}

/// Country and type of a [Pool].
final class PoolFilters {
  /// Parses the JSON object.
  PoolFilters.fromJson(Map<String, Object?> json)
      : geoCountry = asString(json['geo_country']) ?? '',
        type = asString(json['type']) ?? '';

  /// ISO 3166-1 alpha-2.
  final String geoCountry;

  /// `private` or `shared`.
  final String type;
}

/// A sale pool: one per period, country, type and price.
final class Pool {
  /// Parses the JSON object.
  Pool.fromJson(Map<String, Object?> json)
      : filters = PoolFilters.fromJson(asMap(json['filters'])),
        count = asInt(json['count']) ?? 0,
        price = asString(json['price']) ?? '',
        period = asInt(json['period']) ?? 0;

  /// Country and type.
  final PoolFilters filters;

  /// Proxies available at this price.
  final int count;

  /// USD; pass it unchanged to `sale.orderMany` / `sale.batchOrder`.
  final String price;

  /// Days: 1, 7, 14 or 30.
  final int period;
}

/// IP rotation of an [Offer].
final class OfferRotate {
  /// Parses the JSON object.
  OfferRotate.fromJson(Map<String, Object?> json)
      : configurable = asBool(json['configurable']),
        freq = json['freq'] is List ? listOf(json['freq'], asInt) : null;

  /// The interval is configurable (`rotateIpFreq`).
  final bool configurable;

  /// Fixed intervals, minutes; `null` when configurable.
  final List<int>? freq;
}

/// What a purchase from a pool would get (`sale.offer()`).
final class Offer {
  /// Parses the JSON object.
  Offer.fromJson(Map<String, Object?> json)
      : geoCity = listOf(json['geo_city'], asString),
        geoOperator = listOf(json['geo_operator'], asString),
        rotate = objectOrNull(json['rotate'], OfferRotate.fromJson),
        network = listOf(json['network'], asString),
        vpn = asBool(json['vpn']),
        fingerprintSupported = asBool(json['fingerprint_supported']);

  /// Cities.
  final List<String> geoCity;

  /// Operators.
  final List<String> geoOperator;

  /// IP rotation; `null` when unknown.
  final OfferRotate? rotate;

  /// `3g`, `4g`, `5g`.
  final List<String> network;

  /// An OpenVPN config is available.
  final bool vpn;

  /// TCP fingerprints are supported.
  final bool fingerprintSupported;
}

/// Filters as the server stores them: every key present, empty list = any.
final class SaleFilters {
  /// Parses the JSON object.
  SaleFilters.fromJson(Map<String, Object?> json)
      : geoCountry = listOf(json['geo_country'], asString),
        geoRegion = listOf(json['geo_region'], asString),
        geoCity = listOf(json['geo_city'], asString),
        geoOperator = listOf(json['geo_operator'], asString),
        type = listOf(json['type'], asString),
        protocol = listOf(json['protocol'], asString),
        cityRotation = asBool(json['city_rotation']);

  /// Countries.
  final List<String> geoCountry;

  /// Regions.
  final List<String> geoRegion;

  /// Cities.
  final List<String> geoCity;

  /// Operators.
  final List<String> geoOperator;

  /// Types.
  final List<String> type;

  /// Protocols.
  final List<String> protocol;

  /// Only proxies with city rotation.
  final bool cityRotation;
}

/// A queued purchase of several proxies (`sale.batchOrder()`).
final class BatchOrder {
  /// Parses the JSON object.
  BatchOrder.fromJson(Map<String, Object?> json)
      : id = asInt(json['id']) ?? 0,
        userId = asInt(json['user_id']) ?? 0,
        filters = SaleFilters.fromJson(asMap(json['filters'])),
        period = asInt(json['period']) ?? 0,
        price = asString(json['price']) ?? '',
        count = asInt(json['count']) ?? 0,
        status = asString(json['status']) ?? '',
        createdAt = asString(json['created_at']) ?? '',
        updatedAt = asString(json['updated_at']) ?? '';

  /// Batch order id; the created orders carry it as `batchOrderId`.
  final int id;

  /// Owner.
  final int userId;

  /// Pool filters.
  final SaleFilters filters;

  /// Days.
  final int period;

  /// Price of one proxy, USD.
  final String price;

  /// Proxies to buy, 2–10.
  final int count;

  /// `new` in the create answer; later `in_progress`, `success`,
  /// `low_balance`, `out_of_stock`, `failed`, `expired`, `timeout`.
  final String status;

  /// ISO-8601 UTC.
  final String createdAt;

  /// ISO-8601 UTC.
  final String updatedAt;
}

/// A stock notification (`sale.subscribe()`).
final class Subscription {
  /// Parses the JSON object.
  Subscription.fromJson(Map<String, Object?> json)
      : id = asInt(json['id']) ?? 0,
        userId = asInt(json['user_id']) ?? 0,
        email = asString(json['email']) ?? '',
        filters = SaleFilters.fromJson(asMap(json['filters'])),
        period = asInt(json['period']),
        checkAt = asString(json['check_at']),
        satisfiedAt = asString(json['satisfied_at']),
        createdAt = asString(json['created_at']) ?? '',
        updatedAt = asString(json['updated_at']) ?? '';

  /// Subscription id.
  final int id;

  /// Owner.
  final int userId;

  /// Address notified.
  final String email;

  /// Filters.
  final SaleFilters filters;

  /// Days; `null` — any period.
  final int? period;

  /// Last stock check.
  final String? checkAt;

  /// When the notification was sent; `null` while open.
  final String? satisfiedAt;

  /// ISO-8601 UTC.
  final String createdAt;

  /// ISO-8601 UTC.
  final String updatedAt;
}

/// A purchase that runs after a balance top-up (`sale.deferredOrders()`).
final class DeferredOrder {
  /// Parses the JSON object.
  DeferredOrder.fromJson(Map<String, Object?> json)
      : id = asInt(json['id']) ?? 0,
        userId = asInt(json['user_id']) ?? 0,
        paymentOrderId = asInt(json['payment_order_id']),
        shopUserId = asInt(json['shop_user_id']),
        proxyId = asInt(json['proxy_id']),
        filters = SaleFilters.fromJson(asMap(json['filters'])),
        period = asInt(json['period']) ?? 0,
        price = asString(json['price']) ?? '',
        status = asString(json['status']) ?? '',
        orderId = asInt(json['order_id']),
        createdAt = asString(json['created_at']) ?? '',
        updatedAt = asString(json['updated_at']) ?? '';

  /// Deferred order id; reference it in the top-up.
  final int id;

  /// Owner.
  final int userId;

  /// The top-up that runs it.
  final int? paymentOrderId;

  /// Showcase seller.
  final int? shopUserId;

  /// Showcase proxy.
  final int? proxyId;

  /// Pool filters.
  final SaleFilters filters;

  /// Days.
  final int period;

  /// USD.
  final String price;

  /// `new`, `pending`, `success`, `missing`, `low_balance`, `failed`,
  /// `expired`.
  final String status;

  /// The order created on success.
  final int? orderId;

  /// ISO-8601 UTC.
  final String createdAt;

  /// ISO-8601 UTC.
  final String updatedAt;
}
