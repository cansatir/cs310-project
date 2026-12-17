import 'package:expense_tracker/settings/currency_preferences.dart';
import 'package:flutter/material.dart';

class MoneyText extends StatelessWidget {
  const MoneyText(this.amount, {super.key, this.style});

  final double amount;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<CurrencyLoadStatus>(
      valueListenable: CurrencyPreferences.status,
      builder: (context, status, _) {
        if (status != CurrencyLoadStatus.ready) {
          return const SizedBox.shrink();
        }
        final locale = Localizations.localeOf(context).toString();
        return ValueListenableBuilder<ExpenseCurrency>(
          valueListenable: CurrencyPreferences.current,
          builder: (context, currency, _) =>
              Text(currency.format(amount, locale: locale), style: style),
        );
      },
    );
  }
}
