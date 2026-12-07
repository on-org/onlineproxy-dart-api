# Account

> Money and bonus balances, purchase check, rental periods and the service fee — client.account.

All methods can raise `AuthException`, `BannedException`, `RateLimitException` and `TransportException`.

## payment

Money and bonus balances.

```dart
Future<Balances> payment()
```

`Balances`: `payment` (`Payment?`), `bonus` (`Bonus?`). `Payment`: `id`, `idUser`, `spent`, `incomeUsd`, `incomeNow`, `createdAt?`, `updatedAt?`, `balance` — the amounts are `double` here, because the server sends JSON **numbers**, unlike everywhere else. `Bonus`: `id`, `userId`, `balance` (a decimal string), `createdAt?`, `updatedAt?`; `null` until the first bonus. For the money balance as a string use [`client.balance()`](/client#balance).

```dart
final balances = await client.account.payment();
print('${balances.payment?.balance} USD, bonus ${balances.bonus?.balance ?? '0.00'}');
```

## checkBalance

Whether the balances cover `count` proxies at `price` each, and how the payment would be split (bonus balance first).

```dart
Future<BalanceCheck> checkBalance(String price, int count)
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
        price
      </code>
    </td>
    
    <td>
      <code>
        String
      </code>
    </td>
    
    <td>
      Price of one proxy, USD.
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

`BalanceCheck`: `enough`, `lack`, `bonusUsage`, `bonusLeft`, `bonusCredit`, `balanceUsage`, `balanceLeft`, amounts as decimal strings.

```dart
final check = await client.account.checkBalance('2.50', 3);
if (!check.enough) print('top up ${check.lack} USD');
```

Errors: `ValidationException`, `ApiException` with `status` 200 for a billing error (`Payment not found!`).

## periods

Rental periods in days. Deprecated by the server: prefer [`sale.pools()`](/sale#pools).

```dart
Future<List<int>> periods()
```

```dart
final periods = await client.account.periods(); // [1, 7, 14, 30]
```

## fee

The service fee included in catalog prices: `percent` of the price, at least `min`. Purchases below `min` are refused.

```dart
Future<Fee> fee()
```

```dart
final fee = await client.account.fee();
print('${fee.percent} %, at least ${fee.min} USD');
```
