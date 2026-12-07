/// Proxy type.
enum ProxyType {
  /// One user per device.
  private,

  /// The device is shared between several users.
  shared,
}

/// Proxy protocol.
enum Protocol {
  /// HTTP(S) proxy.
  http,

  /// SOCKS5 proxy.
  socks5,
}

/// Proxy filters. Every list: empty = any value.
base class ProxyFilter {
  /// Creates filters.
  const ProxyFilter({
    this.geoCountry = const [],
    this.geoRegion = const [],
    this.geoCity = const [],
    this.geoOperator = const [],
    this.type = const [],
    this.protocol = const [],
  });

  /// Countries, uppercase ISO 3166-1 alpha-2 (`geo_country`).
  final List<String> geoCountry;

  /// Region names (`geo_region`).
  final List<String> geoRegion;

  /// City names (`geo_city`).
  final List<String> geoCity;

  /// Mobile operator names (`geo_operator`).
  final List<String> geoOperator;

  /// Proxy types (`type`).
  final List<ProxyType> type;

  /// Protocols (`protocol`).
  final List<Protocol> protocol;
}

/// Filters of a purchase: [ProxyFilter] plus [cityRotation].
final class OrderFilter extends ProxyFilter {
  /// Creates filters.
  const OrderFilter({
    super.geoCountry,
    super.geoRegion,
    super.geoCity,
    super.geoOperator,
    super.type,
    super.protocol,
    this.cityRotation,
  });

  /// `true` — only proxies with city rotation; `null` — not sent.
  final bool? cityRotation;
}

/// Filters of `sale.offer`: [type] is a single required value there.
final class OfferFilter {
  /// Creates filters.
  const OfferFilter({
    required this.type,
    this.geoCountry = const [],
    this.geoRegion = const [],
    this.geoCity = const [],
    this.geoOperator = const [],
    this.protocol = const [],
    this.cityRotation,
  });

  /// The pool's proxy type.
  final ProxyType type;

  /// Countries (`geo_country`).
  final List<String> geoCountry;

  /// Region names (`geo_region`).
  final List<String> geoRegion;

  /// City names (`geo_city`).
  final List<String> geoCity;

  /// Mobile operator names (`geo_operator`).
  final List<String> geoOperator;

  /// Protocols (`protocol`).
  final List<Protocol> protocol;

  /// `true` — only proxies with city rotation; `null` — not sent.
  final bool? cityRotation;
}

/// [filter] → wire keys (`geo_country`, …, `city_rotation`). Empty lists are
/// dropped. Internal: not exported.
Map<String, Object> filterWire(ProxyFilter? filter) {
  if (filter == null) return {};
  return {
    if (filter.geoCountry.isNotEmpty) 'geo_country': [...filter.geoCountry],
    if (filter.geoRegion.isNotEmpty) 'geo_region': [...filter.geoRegion],
    if (filter.geoCity.isNotEmpty) 'geo_city': [...filter.geoCity],
    if (filter.geoOperator.isNotEmpty) 'geo_operator': [...filter.geoOperator],
    if (filter.type.isNotEmpty) 'type': [for (final t in filter.type) t.name],
    if (filter.protocol.isNotEmpty)
      'protocol': [for (final p in filter.protocol) p.name],
    if (filter case OrderFilter(:final bool cityRotation))
      'city_rotation': cityRotation,
  };
}

/// [filter] of `sale.offer` → wire keys, `type` last as a single value.
Map<String, Object> offerFilterWire(OfferFilter filter) => {
      ...filterWire(OrderFilter(
        geoCountry: filter.geoCountry,
        geoRegion: filter.geoRegion,
        geoCity: filter.geoCity,
        geoOperator: filter.geoOperator,
        protocol: filter.protocol,
        cityRotation: filter.cityRotation,
      )),
      'type': filter.type.name,
    };
