/// Base of every exception thrown by the SDK.
///
/// Sealed: a `switch` over an [OnlineProxyException] covers [ApiException]
/// (and its subclasses) and [TransportException].
sealed class OnlineProxyException implements Exception {
  /// Creates an exception with a human-readable [message].
  const OnlineProxyException(this.message);

  /// Human-readable description. For [ApiException] the server's text: it is
  /// localized, so branch on the class or `status`, never on it.
  final String message;

  @override
  String toString() => '$runtimeType: $message';
}

/// The API answered with an error: a non-2xx status with a JSON body, or a
/// 2xx body that is only `{"error": "..."}` (billing errors of
/// `sale.orderMany`, `sale.batchOrder`, `account.checkBalance`).
base class ApiException extends OnlineProxyException {
  /// Creates the exception.
  const ApiException(
    this.status,
    super.message, {
    this.errors = const {},
    this.body,
  });

  /// HTTP status (`200` for the billing quirk).
  final int status;

  /// Field path (dot notation, e.g. `filters.type`) → messages; `{}` unless
  /// the server sent `errors`.
  final Map<String, List<String>> errors;

  /// The parsed response body.
  final Object? body;

  @override
  String toString() => '$runtimeType($status): $message';
}

/// 401 or 403: missing or wrong token, API access disabled, IP not allowed,
/// or another account's resource.
final class AuthException extends ApiException {
  /// Creates the exception.
  const AuthException(super.status, super.message, {super.errors, super.body});
}

/// 456: the account is banned.
final class BannedException extends ApiException {
  /// Creates the exception.
  const BannedException(super.status, super.message,
      {super.errors, super.body});
}

/// 404: the id in the path does not exist.
final class NotFoundException extends ApiException {
  /// Creates the exception.
  const NotFoundException(super.status, super.message,
      {super.errors, super.body});
}

/// 422: validation failed; see [errors].
final class ValidationException extends ApiException {
  /// Creates the exception.
  const ValidationException(super.status, super.message,
      {super.errors, super.body});
}

/// 429: rate limit or a per-proxy cooldown.
final class RateLimitException extends ApiException {
  /// Creates the exception.
  const RateLimitException(
    super.status,
    super.message, {
    super.errors,
    super.body,
    this.retryAfter,
  });

  /// Seconds from the `Retry-After` header; `null` when the server sent none
  /// (e.g. the subscription limit).
  final int? retryAfter;
}

/// Network failure, request timeout, or a response that is not JSON where
/// JSON was expected.
final class TransportException extends OnlineProxyException {
  /// Creates the exception.
  const TransportException(super.message, {this.status, this.body = ''});

  /// HTTP status, or `null` when no response arrived (network error, timeout).
  final int? status;

  /// Start of the response body (up to 500 characters), empty when none.
  final String body;
}
