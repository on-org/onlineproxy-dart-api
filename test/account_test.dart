// `client.account` through a fake transport with the captures as answers.
import 'package:onlineproxy/onlineproxy.dart';
import 'package:test/test.dart';

import 'helpers.dart';

void main() {
  test('payment: GET v1/user/payment; amounts are numbers, bonus may be null',
      () async {
    final (client, t) =
        fakeClient([json(fixture('get_api_v1_user_payment_200'))]);
    final balances = await client.account.payment();
    final p = balances.payment!;
    expect([p.balance, p.spent, p.incomeUsd, p.idUser], [97.5, 2.5, 0, 288]);
    expect(balances.bonus, isNull);
    expect(path(t.last), 'v1/user/payment');
  });

  test('payment: a bonus record', () async {
    final (client, _) = fakeClient([
      json({
        'data': {
          'payment': null,
          'bonus': {
            'id': 1,
            'user_id': 2,
            'balance': '0.50',
            'created_at': null,
            'updated_at': null,
          },
        },
      }),
    ]);
    final balances = await client.account.payment();
    expect(balances.payment, isNull);
    expect(balances.bonus?.balance, '0.50');
  });

  test('checkBalance: GET v1/user/payment/check-balance?price&count', () async {
    final (client, t) = fakeClient([
      json(fixture('get_api_v1_user_payment_check-balance_200')),
      json(fixture('get_api_v1_user_payment_check-balance_422'), status: 422),
    ]);
    final check = await client.account.checkBalance('1.00', 1);
    expect([
      check.enough,
      check.lack,
      check.bonusCredit,
      check.balanceUsage,
      check.balanceLeft
    ], [
      true,
      '0.00',
      '0.15',
      '1.00',
      '96.50'
    ]);
    expect(path(t.calls[0]), 'v1/user/payment/check-balance');
    expect(query(t.calls[0]), [('price', '1.00'), ('count', '1')]);
    await expectLater(
      client.account.checkBalance('', 0),
      throwsA(isA<ValidationException>().having((e) => e.errors['count'],
          'errors', ['The count field is required.'])),
    );
  });

  test('periods: GET v1/config/periods, unwrapped', () async {
    final (client, t) =
        fakeClient([json(fixture('get_api_v1_config_periods_200'))]);
    expect(await client.account.periods(), [1, 7, 14]);
    expect(path(t.last), 'v1/config/periods');
  });

  test('fee: GET v1/config/fee; percent a number, min a string', () async {
    final (client, t) =
        fakeClient([json(fixture('get_api_v1_config_fee_200'))]);
    final fee = await client.account.fee();
    expect([fee.percent, fee.min], [30, '0.30']);
    expect(path(t.last), 'v1/config/fee');
  });
}
