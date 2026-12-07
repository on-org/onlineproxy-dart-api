import '../json.dart';

/// Money balance record. Amounts are JSON numbers here (the API's exception).
final class Payment {
  /// Parses the JSON object.
  Payment.fromJson(Map<String, Object?> json)
      : id = asInt(json['id']) ?? 0,
        idUser = asInt(json['id_user']) ?? 0,
        spent = asDouble(json['spent']) ?? 0,
        incomeUsd = asDouble(json['income_usd']) ?? 0,
        incomeNow = asDouble(json['income_now']) ?? 0,
        createdAt = asString(json['created_at']),
        updatedAt = asString(json['updated_at']),
        balance = asDouble(json['balance']) ?? 0;

  /// Record id.
  final int id;

  /// User.
  final int idUser;

  /// Spent, USD.
  final double spent;

  /// Seller income, USD.
  final double incomeUsd;

  /// Seller income not yet withdrawable, USD.
  final double incomeNow;

  /// ISO-8601 UTC.
  final String? createdAt;

  /// ISO-8601 UTC.
  final String? updatedAt;

  /// Money balance, USD.
  final double balance;
}

/// Bonus balance.
final class Bonus {
  /// Parses the JSON object.
  Bonus.fromJson(Map<String, Object?> json)
      : id = asInt(json['id']) ?? 0,
        userId = asInt(json['user_id']) ?? 0,
        balance = asString(json['balance']) ?? '',
        createdAt = asString(json['created_at']),
        updatedAt = asString(json['updated_at']);

  /// Record id.
  final int id;

  /// User.
  final int userId;

  /// USD, decimal string.
  final String balance;

  /// ISO-8601 UTC.
  final String? createdAt;

  /// ISO-8601 UTC.
  final String? updatedAt;
}

/// Money and bonus balances (`account.payment()`).
final class Balances {
  /// Parses the JSON object.
  Balances.fromJson(Map<String, Object?> json)
      : payment = objectOrNull(json['payment'], Payment.fromJson),
        bonus = objectOrNull(json['bonus'], Bonus.fromJson);

  /// `null` if the user has no balance record.
  final Payment? payment;

  /// `null` until the first bonus.
  final Bonus? bonus;
}

/// Whether the balances cover a purchase (`account.checkBalance()`).
final class BalanceCheck {
  /// Parses the JSON object.
  BalanceCheck.fromJson(Map<String, Object?> json)
      : enough = asBool(json['enough']),
        lack = asString(json['lack']) ?? '',
        bonusUsage = asString(json['bonus_usage']) ?? '',
        bonusLeft = asString(json['bonus_left']) ?? '',
        bonusCredit = asString(json['bonus_credit']) ?? '',
        balanceUsage = asString(json['balance_usage']) ?? '',
        balanceLeft = asString(json['balance_left']) ?? '';

  /// The balances cover it.
  final bool enough;

  /// Missing amount, USD.
  final String lack;

  /// Paid from the bonus balance, USD.
  final String bonusUsage;

  /// Bonus balance left, USD.
  final String bonusLeft;

  /// Bonus credited for the purchase, USD.
  final String bonusCredit;

  /// Paid from the money balance, USD.
  final String balanceUsage;

  /// Money balance left, USD.
  final String balanceLeft;
}

/// The service fee included in catalog prices (`account.fee()`).
final class Fee {
  /// Parses the JSON object.
  Fee.fromJson(Map<String, Object?> json)
      : percent = asDouble(json['percent']) ?? 0,
        min = asString(json['min']) ?? '';

  /// Percent of the buyer price (a number).
  final double percent;

  /// Minimum fee and minimum price of one proxy, USD.
  final String min;
}
