import 'package:expense_tracker/providers/expense_provider.dart';
import 'package:expense_tracker/settings/currency_preferences.dart';
import 'package:expense_tracker/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

/// Keep totals, actions and currency labels consistent on both spending tabs.
class ExpenseContent extends StatelessWidget {
  const ExpenseContent({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final expenses = context.watch<ExpenseProvider>();
    return ValueListenableBuilder<CurrencyLoadStatus>(
      valueListenable: CurrencyPreferences.status,
      child: child,
      builder: (context, status, content) {
        if (expenses.isLoading || status == CurrencyLoadStatus.loading) {
          return const Center(
            child: CircularProgressIndicator(
              semanticsLabel: 'Loading expenses',
            ),
          );
        }
        final currencyError = status == CurrencyLoadStatus.error;
        if (currencyError || expenses.loadError != null) {
          return Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(AppTheme.pagePadding),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    currencyError
                        ? 'Could not load currency.'
                        : expenses.loadError!,
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: AppTheme.mediumSpacing),
                  FilledButton.icon(
                    onPressed: currencyError
                        ? () => CurrencyPreferences.setUser(expenses.userId)
                        : expenses.load,
                    icon: const Icon(Icons.refresh),
                    label: const Text('Retry'),
                  ),
                ],
              ),
            ),
          );
        }
        return content!;
      },
    );
  }
}
