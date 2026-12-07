/// Lenient readers of decoded JSON, shared by the models.
///
/// The models never throw on a shape quirk: a missing or mistyped field gets
/// the documented fallback (`null` for nullable fields).
library;

/// JSON object as a map; `{}` for `[]` (PHP empty map), `null` or other types.
Map<String, Object?> asMap(Object? value) =>
    value is Map ? value.cast<String, Object?>() : const {};

/// JSON object as a map, or `null` when it is not an object.
Map<String, Object?>? asMapOrNull(Object? value) =>
    value is Map ? value.cast<String, Object?>() : null;

/// JSON array as a list; `[]` for anything else.
List<Object?> asList(Object? value) =>
    value is List ? value.cast<Object?>() : const [];

/// A list that may arrive as an object with numeric keys
/// (`{"0":"RU","2":"BG"}`): its values, in order. `[]` for anything else.
List<Object?> listish(Object? value) {
  if (value is List) return value.cast<Object?>();
  if (value is Map) return value.values.cast<Object?>().toList();
  return const [];
}

/// Number from a number or a numeric string; `null` when missing or not numeric.
double? asDouble(Object? value) {
  if (value is num) return value.isFinite ? value.toDouble() : null;
  if (value is String && value.trim().isNotEmpty) {
    final n = double.tryParse(value.trim());
    return n != null && n.isFinite ? n : null;
  }
  return null;
}

/// Integer from an int, an integral double or a numeric string; else `null`.
int? asInt(Object? value) {
  if (value is int) return value;
  final d = asDouble(value);
  return d != null && d == d.truncateToDouble() ? d.toInt() : null;
}

/// String from a string or a number; else `null`.
String? asString(Object? value) {
  if (value is String) return value;
  if (value is int) return value.toString();
  if (value is double) {
    return value == value.truncateToDouble()
        ? value.toInt().toString()
        : value.toString();
  }
  return null;
}

/// Boolean from a bool, `1`/`0` or `"1"`/`"true"`; `null` otherwise.
bool? asBoolOrNull(Object? value) {
  if (value is bool) return value;
  if (value is num) return value != 0;
  if (value is String) {
    if (value == '1' || value == 'true') return true;
    if (value == '0' || value == 'false') return false;
  }
  return null;
}

/// [asBoolOrNull] with a [fallback].
bool asBool(Object? value, [bool fallback = false]) =>
    asBoolOrNull(value) ?? fallback;

/// List of [read] results; items it rejects (`null`) are skipped.
List<T> listOf<T>(Object? value, T? Function(Object? value) read) => [
      for (final raw in asList(value))
        if (read(raw) case final T v) v,
    ];

/// List of objects parsed by [fromJson]; non-object items are skipped.
List<T> objects<T>(
  Object? value,
  T Function(Map<String, Object?> json) fromJson,
) =>
    [
      for (final raw in asList(value))
        if (raw is Map) fromJson(raw.cast<String, Object?>()),
    ];

/// An object parsed by [fromJson], or `null` when [value] is not an object.
T? objectOrNull<T>(
  Object? value,
  T Function(Map<String, Object?> json) fromJson,
) =>
    value is Map ? fromJson(value.cast<String, Object?>()) : null;
