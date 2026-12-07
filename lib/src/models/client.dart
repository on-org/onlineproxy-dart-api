import '../json.dart';

/// Account balance (`client.balance()`).
final class Balance {
  /// Parses the JSON object.
  Balance.fromJson(Map<String, Object?> json)
      : balance = asString(json['balance']) ?? '0.00';

  /// USD, a decimal string with 2 decimals (`"97.50"`); negative when below
  /// zero.
  final String balance;
}

/// A city of [AvailableFilters.geoCity].
final class FilterCity {
  /// Parses the JSON object.
  FilterCity.fromJson(Map<String, Object?> json)
      : geoCity = asString(json['geo_city']) ?? '',
        geoCountry = asString(json['geo_country']) ?? '';

  /// City name.
  final String geoCity;

  /// Its country.
  final String geoCountry;
}

/// An operator of [AvailableFilters.geoOperator].
final class FilterOperator {
  /// Parses the JSON object.
  FilterOperator.fromJson(Map<String, Object?> json)
      : geoOperator = asString(json['geo_operator']) ?? '',
        geoCountry = asString(json['geo_country']) ?? '';

  /// Operator name.
  final String geoOperator;

  /// Its country.
  final String geoCountry;
}

/// `client.filters()`: lists normalized to lists, in order (the server may
/// send objects with numeric keys).
final class AvailableFilters {
  /// Parses the JSON object.
  AvailableFilters.fromJson(Map<String, Object?> json)
      : geoCountry = [
          for (final v in listish(json['geo_country'])) asString(v)
        ],
        geoRegion = [for (final v in listish(json['geo_region'])) asString(v)],
        geoCity = [
          for (final v in listish(json['geo_city']))
            if (v is Map) FilterCity.fromJson(v.cast<String, Object?>()),
        ],
        geoOperator = [
          for (final v in listish(json['geo_operator']))
            if (v is Map) FilterOperator.fromJson(v.cast<String, Object?>()),
        ],
        type = [
          for (final v in listish(json['type']))
            if (asString(v) case final String s) s,
        ],
        protocol = [
          for (final v in listish(json['protocol']))
            if (asString(v) case final String s) s,
        ];

  /// Countries; may contain `null` (a device without a country).
  final List<String?> geoCountry;

  /// Regions; may contain `null` (a device without a region).
  final List<String?> geoRegion;

  /// Cities with their country.
  final List<FilterCity> geoCity;

  /// Operators with their country.
  final List<FilterOperator> geoOperator;

  /// `private`, `shared`.
  final List<String> type;

  /// `http`, `socks5`.
  final List<String> protocol;
}

/// A purchase period with its current minimum price.
final class Tariff {
  /// Parses the JSON object.
  Tariff.fromJson(Map<String, Object?> json)
      : period = asInt(json['period']) ?? 0,
        price = asString(json['price']) ?? '';

  /// Days.
  final int period;

  /// Minimum price for the period, USD (`"2.50"`): pass it unchanged to
  /// `client.order`.
  final String price;
}

/// A purchased proxy (Client API `ProxyResource`). The same object as an
/// order of `client.orders`: [id] works there too.
final class Proxy {
  /// Parses the JSON object.
  Proxy.fromJson(Map<String, Object?> json)
      : id = asInt(json['id']) ?? 0,
        login = asString(json['login']),
        password = asString(json['password']),
        protocol = asString(json['protocol']) ?? '',
        host = asString(json['host']) ?? '',
        port = asInt(json['port']) ?? 0,
        geoCountry = asString(json['geo_country']) ?? '',
        geoCity = asString(json['geo_city']),
        geoOperator = asString(json['geo_operator']),
        private = asBool(json['private']),
        rotateIpUrl = asString(json['rotate_ip_url']),
        rotateIpFreq = asInt(json['rotate_ip_freq']) ?? 0,
        rotateIpFreqOptions = json['rotate_ip_freq_options'] is List
            ? listOf(json['rotate_ip_freq_options'], asInt)
            : null,
        cityRotation = asBool(json['city_rotation']),
        rotateCityFreq = asInt(json['rotate_city_freq']) ?? 0,
        startAt = asString(json['start_at']) ?? '',
        stopAt = asString(json['stop_at']) ?? '';

  /// Proxy (order) id.
  final int id;

  /// Login; `null` when the proxy has none.
  final String? login;

  /// Password; `null` when the proxy has none.
  final String? password;

  /// `http` or `socks5`.
  final String protocol;

  /// Host name or IP.
  final String host;

  /// Port.
  final int port;

  /// Country, ISO 3166-1 alpha-2.
  final String geoCountry;

  /// City, if known.
  final String? geoCity;

  /// Mobile operator, if known.
  final String? geoOperator;

  /// `true` — private, `false` — shared.
  final bool private;

  /// `/rotate` URL with the proxy token; `null` when the IP cannot be rotated
  /// on demand. Anyone with it can rotate the IP: keep it secret.
  final String? rotateIpUrl;

  /// Automatic IP rotation, minutes (0–60); `0` — off.
  final int rotateIpFreq;

  /// Fixed intervals enforced by the provider; `null` when configurable via
  /// [rotateIpFreq] or unsupported.
  final List<int>? rotateIpFreqOptions;

  /// Server rotation within the city is supported.
  final bool cityRotation;

  /// City rotation frequency, hours (`0`, `2`, `8`, `12`, `24`); `0` — off.
  final int rotateCityFreq;

  /// Start, ISO-8601 UTC.
  final String startAt;

  /// End, ISO-8601 UTC.
  final String stopAt;
}

/// TCP-fingerprint profiles of a private proxy.
final class FingerprintProfiles {
  /// Parses the JSON object.
  FingerprintProfiles.fromJson(Map<String, Object?> json)
      : profiles = listOf(json['profiles'], asString),
        current = asString(json['current']);

  /// Values accepted by `client.setFingerprint`.
  final List<String> profiles;

  /// The current profile; `null` — the provider default.
  final String? current;
}
