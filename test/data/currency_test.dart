import 'dart:convert';
import 'dart:typed_data';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mi_bolsillo/core/currency/app_currency.dart';
import 'package:mi_bolsillo/core/currency/money.dart';
import 'package:mi_bolsillo/data/finance_database.dart';
import 'package:mi_bolsillo/data/ledger.dart';
import 'package:mi_bolsillo/data/local_backup.dart';
import 'package:mi_bolsillo/data/local_detection.dart';
import 'package:mi_bolsillo/data/local_repositories.dart';
import 'package:mi_bolsillo/features/profile/domain/user_settings.dart';
import 'package:mi_bolsillo/core/formatting/exports.dart';

class _Bridge extends NotificationBridge {
  int peeks = 0;
  @override
  Future<List<Map<String, dynamic>>> peek() async {
    peeks++;
    return [];
  }
}

void main() {
  test(
    'catalog has unique codes and exact integer round trips for every currency',
    () {
      expect(AppCurrency.all.length, greaterThan(150));
      expect(
        AppCurrency.all.map((c) => c.code).toSet().length,
        AppCurrency.all.length,
      );
      for (final c in AppCurrency.all) {
        final money = Money(c);
        for (final amount in [0, 1, 123456789, 9007199254740991]) {
          expect(
            money.parseDigits(money.formatDigits(amount)),
            amount,
            reason: c.code,
          );
        }
      }
      expect(Money(AppCurrency.byCode('USD')).parseDigits('1.250,50'), 125050);
      expect(Money(AppCurrency.byCode('USD')).parseDigits('12,345'), isNull);
      expect(Money(AppCurrency.byCode('JPY')).parseDigits('12,50'), isNull);
      expect(Money(AppCurrency.byCode('KWD')).parseDigits('12,345'), 12345);
      expect(Money(AppCurrency.byCode('COP')).format(1250), '\$1.250 COP');
    },
  );
  test('currency persists, salary uses minor units, changes cannot relabel history', () async {
    final db = FinanceDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final repo = LocalSettings(Ledger(db));
    await repo.configureIncome(
      UserSettings.defaults().copyWith(
        currencyCode: 'USD',
        monthlyIncomeCop: 125050,
        onboardingCompleted: true,
      ),
    );
    expect((await LocalSettings(Ledger(db)).getSettings()).currencyCode, 'USD');
    final row = await db.select(db.movements).getSingle();
    expect(row.amount, 125050);
    await expectLater(
      repo.updateSettings(
        (await repo.getSettings()).copyWith(currencyCode: 'EUR'),
      ),
      throwsFormatException,
    );
    expect((await repo.getSettings()).currencyCode, 'USD');
    expect((await db.select(db.movements).getSingle()).amount, 125050);
    final csv = movementCsv([
      Ledger(db).asTransaction(row),
    ], currencyCode: 'USD');
    expect(csv, contains('Monto USD'));
    expect(csv, contains('1250.50'));
    final bridge = _Bridge();
    await LocalDetection(Ledger(db), bridge).importQueue();
    expect(bridge.peeks, 0);
    await expectLater(
      LocalDetection(Ledger(db), bridge).setEnabled(true),
      throwsFormatException,
    );
  });
  test(
    'backup currency and precision survive restore, mismatches rejected',
    () async {
      final db = FinanceDatabase(NativeDatabase.memory());
      final target = FinanceDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      addTearDown(target.close);
      await LocalSettings(Ledger(db)).configureIncome(
        UserSettings.defaults().copyWith(
          currencyCode: 'PEN',
          monthlyIncomeCop: 12345,
        ),
      );
      final bytes = await LocalBackup(db).export();
      final backup = LocalBackup(target);
      await backup.restore(backup.prepare(bytes));
      expect(
        (await LocalSettings(Ledger(target)).getSettings()).currencyCode,
        'PEN',
      );
      expect((await target.select(target.movements).getSingle()).amount, 12345);
      final data = jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>;
      data['moneyDecimals'] = 0;
      expect(
        () => backup.prepare(Uint8List.fromList(utf8.encode(jsonEncode(data)))),
        throwsFormatException,
      );
      data['moneyDecimals'] = 2;
      data['currency'] = 'USD';
      expect(
        () => backup.prepare(Uint8List.fromList(utf8.encode(jsonEncode(data)))),
        throwsFormatException,
      );
    },
  );
  test(
    'old COP settings and backups keep their original integer values',
    () async {
      final db = FinanceDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      await LocalSettings(Ledger(db)).configureIncome(
        UserSettings.defaults().copyWith(monthlyIncomeCop: 1250),
      );
      final backup = LocalBackup(db);
      final data = jsonDecode(
        utf8.decode(await backup.export()),
      ) as Map<String, dynamic>;
      data['formatVersion'] = 2;
      data.remove('currency');
      data.remove('moneyDecimals');
      final pref = (data['preferences'] as List).single;
      final payload =
          jsonDecode(pref['payload'] as String) as Map<String, dynamic>;
      payload.remove('currency');
      pref['payload'] = jsonEncode(payload);
      await backup.restore(
        backup.prepare(Uint8List.fromList(utf8.encode(jsonEncode(data)))),
      );
      expect(
        (await LocalSettings(Ledger(db)).getSettings()).currencyCode,
        'COP',
      );
      expect((await db.select(db.movements).getSingle()).amount, 1250);
      expect(await backup.export(), isNotEmpty);
    },
  );
}
