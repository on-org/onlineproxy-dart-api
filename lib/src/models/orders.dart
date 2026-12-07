import 'dart:typed_data';

import '../json.dart';

/// An order: a bought proxy (`OrderResource`). Its [id] is the proxy id of
/// the Client API.
base class Order {
  /// Parses the JSON object.
  Order.fromJson(Map<String, Object?> json)
      : id = asInt(json['id']) ?? 0,
        proxyId = asInt(json['proxy_id']) ?? 0,
        userId = asInt(json['user_id']) ?? 0,
        login = asString(json['login']) ?? '',
        password = asString(json['password']) ?? '',
        protocol = asString(json['protocol']) ?? '',
        host = asString(json['host']) ?? '',
        port = asInt(json['port']) ?? 0,
        ipVersion = asString(json['ip_version']) ?? '',
        private = asBool(json['private']),
        geoCountry = asString(json['geo_country']) ?? '',
        geoRegion = asString(json['geo_region']),
        geoCity = asString(json['geo_city']),
        geoOperator = asString(json['geo_operator']),
        rotateIpToken = asString(json['rotate_ip_token']),
        rotateIpFreq = asInt(json['rotate_ip_freq']) ?? 0,
        ipRotatedAt = asString(json['ip_rotated_at']),
        cityRotation = asBool(json['city_rotation']),
        rotateCityFreq = asInt(json['rotate_city_freq']) ?? 0,
        cityRotatedAt = asString(json['city_rotated_at']),
        credentialsChangedAt = asString(json['credentials_changed_at']),
        credentialsChangeSeenAt = asString(json['credentials_change_seen_at']),
        fingerprint = asString(json['fingerprint']),
        price = asString(json['price']) ?? '',
        fee = asString(json['fee']) ?? '',
        income = asString(json['income']) ?? '',
        bonus = asString(json['bonus']),
        prolongPeriod = asInt(json['prolong_period']),
        prolongStatus = asString(json['prolong_status']),
        prolongOrderId = asInt(json['prolong_order_id']),
        period = asInt(json['period']) ?? 0,
        batchOrderId = asInt(json['batch_order_id']),
        stopAt = asString(json['stop_at']) ?? '',
        createdAt = asString(json['created_at']),
        updatedAt = asString(json['updated_at']);

  /// Order id (= proxy id of the Client API).
  final int id;

  /// Equipment id.
  final int proxyId;

  /// Buyer.
  final int userId;

  /// Login.
  final String login;

  /// Password.
  final String password;

  /// `http` or `socks5`.
  final String protocol;

  /// Host name or IP.
  final String host;

  /// Port.
  final int port;

  /// `IPv4` or `IPv6`.
  final String ipVersion;

  /// `true` — private, `false` — shared.
  final bool private;

  /// Country, ISO 3166-1 alpha-2.
  final String geoCountry;

  /// Region.
  final String? geoRegion;

  /// City.
  final String? geoCity;

  /// Mobile operator.
  final String? geoOperator;

  /// Rotation token; `null` unless the order supports configurable IP
  /// rotation. Keep it secret.
  final String? rotateIpToken;

  /// Automatic IP rotation, minutes (0–60); `0` — off.
  final int rotateIpFreq;

  /// Last IP rotation.
  final String? ipRotatedAt;

  /// Server rotation within the city is supported.
  final bool cityRotation;

  /// City rotation frequency, hours; `0` — off.
  final int rotateCityFreq;

  /// Last city rotation.
  final String? cityRotatedAt;

  /// Last credentials change.
  final String? credentialsChangedAt;

  /// When the buyer saw the last credentials change.
  final String? credentialsChangeSeenAt;

  /// TCP-fingerprint profile; `null` — the provider default.
  final String? fingerprint;

  /// USD, decimal string.
  final String price;

  /// Service fee, USD.
  final String fee;

  /// Seller income, USD.
  final String income;

  /// Paid from the bonus balance, USD.
  final String? bonus;

  /// Auto-renewal period, days; `null` — off.
  final int? prolongPeriod;

  /// Last auto-renewal: `success`, `low_balance`, `missing`, `out_of_stock`,
  /// `failed`.
  final String? prolongStatus;

  /// The order created by the last auto-renewal.
  final int? prolongOrderId;

  /// Days.
  final int period;

  /// The batch order that bought it.
  final int? batchOrderId;

  /// End, ISO-8601 UTC.
  final String stopAt;

  /// ISO-8601 UTC.
  final String? createdAt;

  /// ISO-8601 UTC.
  final String? updatedAt;
}

/// The equipment of a [BuyerOrder].
final class OrderProxy {
  /// Parses the JSON object.
  OrderProxy.fromJson(Map<String, Object?> json)
      : id = asInt(json['id']) ?? 0,
        hostname = asString(json['hostname']);

  /// Equipment id.
  final int id;

  /// Host name, if any.
  final String? hostname;
}

/// Cashback of an order.
final class Cashback {
  /// Parses the JSON object.
  Cashback.fromJson(Map<String, Object?> json)
      : id = asInt(json['id']) ?? 0,
        orderId = asInt(json['order_id']) ?? 0,
        percent = asDouble(json['percent']),
        refund = asString(json['refund']) ?? '',
        writeOff = asString(json['write_off']) ?? '',
        userId = asInt(json['user_id']),
        createdAt = asString(json['created_at']),
        updatedAt = asString(json['updated_at']);

  /// Cashback id.
  final int id;

  /// Order.
  final int orderId;

  /// Percent.
  final double? percent;

  /// Refunded, USD.
  final String refund;

  /// Written off, USD.
  final String writeOff;

  /// User.
  final int? userId;

  /// ISO-8601 UTC.
  final String? createdAt;

  /// ISO-8601 UTC.
  final String? updatedAt;
}

/// A bonus-balance transaction of an order.
final class BonusTransaction {
  /// Parses the JSON object.
  BonusTransaction.fromJson(Map<String, Object?> json)
      : id = asInt(json['id']) ?? 0,
        bonusId = asInt(json['bonus_id']) ?? 0,
        type = asString(json['type']) ?? '',
        kind = asString(json['kind']) ?? '',
        amount = asString(json['amount']) ?? '',
        before = asString(json['before']) ?? '',
        after = asString(json['after']) ?? '',
        orderId = asInt(json['order_id']) ?? 0,
        createdAt = asString(json['created_at']) ?? '';

  /// Transaction id.
  final int id;

  /// Bonus balance.
  final int bonusId;

  /// `credit` or `debit`.
  final String type;

  /// `order`.
  final String kind;

  /// USD.
  final String amount;

  /// Balance before, USD.
  final String before;

  /// Balance after, USD.
  final String after;

  /// Order.
  final int orderId;

  /// `Y-m-d H:i:s` in UTC+3, not ISO-8601.
  final String createdAt;
}

/// An order of `orders.list()`: [Order] plus loaded relations.
final class BuyerOrder extends Order {
  /// Parses the JSON object.
  BuyerOrder.fromJson(super.json)
      : proxy = OrderProxy.fromJson(asMap(json['proxy'])),
        cashback = objectOrNull(json['cashback'], Cashback.fromJson),
        debitBonusTransaction = objectOrNull(
            json['debit_bonus_transaction'], BonusTransaction.fromJson),
        creditBonusTransaction = objectOrNull(
            json['credit_bonus_transaction'], BonusTransaction.fromJson),
        super.fromJson();

  /// The equipment.
  final OrderProxy proxy;

  /// Cashback, if any.
  final Cashback? cashback;

  /// Bonus spent on the order.
  final BonusTransaction? debitBonusTransaction;

  /// Bonus credited for the order.
  final BonusTransaction? creditBonusTransaction;
}

/// `links` of a [Page].
final class PageLinks {
  /// Parses the JSON object.
  PageLinks.fromJson(Map<String, Object?> json)
      : first = asString(json['first']) ?? '',
        last = asString(json['last']) ?? '',
        prev = asString(json['prev']),
        next = asString(json['next']);

  /// URL of the first page.
  final String first;

  /// URL of the last page.
  final String last;

  /// URL of the previous page, if any.
  final String? prev;

  /// URL of the next page, if any.
  final String? next;
}

/// One link of [PageMeta.links].
final class PageLink {
  /// Parses the JSON object.
  PageLink.fromJson(Map<String, Object?> json)
      : url = asString(json['url']),
        label = asString(json['label']) ?? '',
        page = asInt(json['page']),
        active = asBool(json['active']);

  /// URL; `null` for a disabled previous/next link.
  final String? url;

  /// Label (`1`, `&laquo; Previous`, `Next &raquo;`).
  final String label;

  /// Page number, if any.
  final int? page;

  /// The current page.
  final bool active;
}

/// `meta` of a [Page].
final class PageMeta {
  /// Parses the JSON object.
  PageMeta.fromJson(Map<String, Object?> json)
      : currentPage = asInt(json['current_page']) ?? 1,
        from = asInt(json['from']),
        lastPage = asInt(json['last_page']) ?? 1,
        links = objects(json['links'], PageLink.fromJson),
        path = asString(json['path']) ?? '',
        perPage = asInt(json['per_page']) ?? 0,
        to = asInt(json['to']),
        total = asInt(json['total']) ?? 0;

  /// This page, from 1.
  final int currentPage;

  /// Index of the first item, from 1; `null` on an empty page.
  final int? from;

  /// Last page.
  final int lastPage;

  /// Pagination links.
  final List<PageLink> links;

  /// URL without the query.
  final String path;

  /// Items per page.
  final int perPage;

  /// Index of the last item; `null` on an empty page.
  final int? to;

  /// Items on all pages.
  final int total;
}

/// A Laravel paginator page.
final class Page<T> {
  /// Parses the JSON object; each `data` item with [item].
  Page.fromJson(
    Map<String, Object?> json,
    T Function(Map<String, Object?> json) item,
  )   : data = objects(json['data'], item),
        links = PageLinks.fromJson(asMap(json['links'])),
        meta = PageMeta.fromJson(asMap(json['meta']));

  /// Items of this page.
  final List<T> data;

  /// Page URLs.
  final PageLinks links;

  /// Page numbers and totals.
  final PageMeta meta;
}

/// Answer of `orders.rotate()`.
final class OrderRotation {
  /// Parses the JSON object.
  OrderRotation.fromJson(Map<String, Object?> json)
      : rotateIpAvailableIn = asInt(json['rotate_ip_available_in']) ?? 0;

  /// Seconds until the next rotation is allowed.
  final int rotateIpAvailableIn;
}

/// Connection settings of an order.
final class Credentials {
  /// Parses the JSON object.
  Credentials.fromJson(Map<String, Object?> json)
      : protocol = asString(json['protocol']) ?? '',
        host = asString(json['host']) ?? '',
        port = asInt(json['port']) ?? 0,
        login = asString(json['login']) ?? '',
        password = asString(json['password']) ?? '';

  /// `http` or `socks5`.
  final String protocol;

  /// Host name or IP.
  final String host;

  /// Port.
  final int port;

  /// Login.
  final String login;

  /// Password.
  final String password;
}

/// The IP address seen through the proxy.
final class ExternalIp {
  /// Parses the JSON object.
  ExternalIp.fromJson(Map<String, Object?> json)
      : ip = asString(json['ip']) ?? '';

  /// IPv4 or IPv6.
  final String ip;
}

/// A downloaded VPN configuration.
final class VpnConfig {
  /// Creates the value.
  const VpnConfig({
    required this.contentType,
    required this.filename,
    required this.bytes,
  });

  /// `text/plain` (`.ovpn`) or `application/zip`.
  final String contentType;

  /// From `Content-Disposition`, e.g. `config.ovpn`; `null` when absent.
  final String? filename;

  /// The file.
  final Uint8List bytes;
}

/// One changed attribute: old and new value.
final class Change<T> {
  /// Creates the value.
  const Change(this.from, this.to);

  /// Old value.
  final T? from;

  /// New value: apply it.
  final T? to;
}

/// Attributes changed by a protocol change or a recovery replacement. An
/// unchanged attribute is `null`.
final class Changes {
  /// Parses the JSON object (`[]` = nothing changed).
  Changes.fromJson(Map<String, Object?> json)
      : protocol = _change(json['protocol'], asString),
        login = _change(json['login'], asString),
        password = _change(json['password'], asString),
        host = _change(json['host'], asString),
        port = _change(json['port'], asInt),
        proxyId = _change(json['proxy_id'], asInt);

  /// Protocol.
  final Change<String>? protocol;

  /// Login.
  final Change<String>? login;

  /// Password.
  final Change<String>? password;

  /// Host.
  final Change<String>? host;

  /// Port.
  final Change<int>? port;

  /// Equipment id.
  final Change<int>? proxyId;
}

Change<T>? _change<T>(Object? value, T? Function(Object? v) read) =>
    value is Map ? Change(read(value['from']), read(value['to'])) : null;

/// A protocol change of an order (`orders.changeProtocol()`).
final class ProtocolChange {
  /// Parses the JSON object.
  ProtocolChange.fromJson(Map<String, Object?> json)
      : id = asInt(json['id']) ?? 0,
        orderId = asInt(json['order_id']) ?? 0,
        changes = Changes.fromJson(asMap(json['changes'])),
        createdAt = asString(json['created_at']) ?? '',
        updatedAt = asString(json['updated_at']) ?? '';

  /// Change id.
  final int id;

  /// Order.
  final int orderId;

  /// Changed attributes; apply the `to` values.
  final Changes changes;

  /// ISO-8601 UTC.
  final String createdAt;

  /// ISO-8601 UTC.
  final String updatedAt;
}

/// A recovery of a non-working private proxy.
final class ProxyRecovery {
  /// Parses the JSON object.
  ProxyRecovery.fromJson(Map<String, Object?> json)
      : id = asInt(json['id']) ?? 0,
        orderId = asInt(json['order_id']) ?? 0,
        replaceAllowed = asBool(json['replace_allowed']),
        state = asString(json['state']) ?? '',
        precheck = asBoolOrNull(json['precheck']),
        reboot = asString(json['reboot']),
        postcheck = asBoolOrNull(json['postcheck']),
        replace = asString(json['replace']),
        replaceChanges = json['replace_changes'] == null
            ? null
            : Changes.fromJson(asMap(json['replace_changes'])),
        status = asString(json['status']),
        ticketId = asInt(json['ticket_id']),
        availableIn = asInt(json['available_in']) ?? 0,
        createdAt = asString(json['created_at']),
        updatedAt = asString(json['updated_at']);

  /// Recovery id.
  final int id;

  /// Order.
  final int orderId;

  /// Replacing the equipment or the proxy is allowed.
  final bool replaceAllowed;

  /// `new`, `precheck`, `reboot`, `postcheck`, `replace`.
  final String state;

  /// Health check before the reboot.
  final bool? precheck;

  /// `success`, `throttle`, `fail`.
  final String? reboot;

  /// Health check after the reboot.
  final bool? postcheck;

  /// `equipment`, `proxy`, `out_of_stock`.
  final String? replace;

  /// `null` unless replaced; all fields `null` when nothing changed.
  final Changes? replaceChanges;

  /// `success`, `fail`, `expired`; `null` while in progress.
  final String? status;

  /// Support ticket, if one was opened.
  final int? ticketId;

  /// Seconds until the next recovery is allowed.
  final int availableIn;

  /// ISO-8601 UTC.
  final String? createdAt;

  /// ISO-8601 UTC.
  final String? updatedAt;
}

/// Feedback of an order.
final class Feedback {
  /// Parses the JSON object.
  Feedback.fromJson(Map<String, Object?> json)
      : id = asInt(json['id']) ?? 0,
        orderId = asInt(json['order_id']) ?? 0,
        rating = asBoolOrNull(json['rating']),
        review = asString(json['review']),
        createdAt = asString(json['created_at']) ?? '',
        updatedAt = asString(json['updated_at']) ?? '';

  /// Feedback id.
  final int id;

  /// Order.
  final int orderId;

  /// `true` — good, `false` — bad.
  final bool? rating;

  /// 4–255 characters.
  final String? review;

  /// ISO-8601 UTC.
  final String createdAt;

  /// ISO-8601 UTC.
  final String updatedAt;
}
