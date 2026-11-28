import 'package:flutter/widgets.dart';
import 'package:flutter/services.dart';

import '../formatting/cop_formatter.dart';
import 'app_currency.dart';

/// All domain integers use the selected currency's smallest supported unit.
class Money {
  Money(this.currency);
  final AppCurrency currency;
  String get code => currency.code;
  int get scale => currency.scale;
  String get symbol => currency.symbol;
  String formatDigits(int amount) {
    final digits = amount.abs().toString().padLeft(currency.decimals + 1, '0');
    final split = digits.length - currency.decimals;
    final whole = digits
        .substring(0, split)
        .replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => '.');
    return currency.decimals == 0 ? whole : '$whole,${digits.substring(split)}';
  }

  String decimalString(int amount) =>
      formatDigits(amount).replaceAll('.', '').replaceAll(',', '.');
  String format(int amount, {bool includeCurrency = true}) {
    final sign = amount < 0 ? '-' : '';
    if (code == 'COP') {
      return CopFormatter.format(amount, includeCurrency: includeCurrency);
    }
    return '$sign${formatDigits(amount)}${includeCurrency ? ' $code' : ''}';
  }

  String formatSigned(
    int amount, {
    required bool isPositive,
    bool includeCurrency = true,
  }) =>
      '${isPositive ? '+' : '-'}${format(amount.abs(), includeCurrency: includeCurrency)}';
  int? parseDigits(String raw) {
    if (code == 'COP') return CopFormatter.parseDigits(raw);
    var value = raw.trim();
    value = value.replaceFirst(
      RegExp('^${RegExp.escape(code)}\\s*', caseSensitive: false),
      '',
    );
    value = value.replaceFirst(
      RegExp('\\s*${RegExp.escape(code)}\$', caseSensitive: false),
      '',
    );
    final match = RegExp(r'^(\d{1,3}(?:\.\d{3})+|\d+)(?:,(\d+))?$')
        .firstMatch(value);
    if (match == null) return null;
    final fraction = match.group(2) ?? '';
    if (fraction.length > currency.decimals) return null;
    final digits =
        '${match.group(1)!.replaceAll('.', '')}${fraction.padRight(currency.decimals, '0')}';
    final parsed = int.tryParse(digits);
    return parsed != null && parsed <= 9007199254740991 ? parsed : null;
  }

  TextInputFormatter get inputFormatter => code == 'COP'
      ? CopFormatter.inputFormatter
      : TextInputFormatter.withFunction((old, next) => next);
  static Money of(BuildContext context) =>
      context.getInheritedWidgetOfExactType<MoneyScope>()?.money ??
      Money(AppCurrency.byCode('COP'));
}

class MoneyScope extends InheritedWidget {
  const MoneyScope({super.key, required this.money, required super.child});
  final Money money;
  @override
  bool updateShouldNotify(MoneyScope oldWidget) =>
      money.code != oldWidget.money.code;
}
