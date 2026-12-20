import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:expense_tracker/models/expense.dart';
import 'package:expense_tracker/providers/expense_provider.dart';
import 'package:expense_tracker/services/summary_preferences.dart';
import 'package:expense_tracker/theme/app_theme.dart';
import 'package:expense_tracker/utils/monthly_summary.dart';
import 'package:expense_tracker/widgets/shared/money_text.dart';
import 'package:expense_tracker/widgets/shared/month_selector.dart';
import 'package:expense_tracker/widgets/shared/monthly_total_card.dart';

class SummaryScreen extends StatelessWidget {
  const SummaryScreen({super.key, this.preferences});

  final SummaryPreferences? preferences;

  @override
  Widget build(BuildContext context) {
    final userId = context.select<ExpenseProvider, String?>(
      (provider) => provider.userId,
    );
    return Scaffold(
      appBar: AppBar(title: const Text('Summary')),
      body: SafeArea(
        child: userId == null
            ? const Center(child: Text('Sign in to view your summary.'))
            : _UserSummary(
                key: ValueKey(userId),
                userId: userId,
                preferences: preferences ?? SummaryPreferences.instance,
              ),
      ),
    );
  }
}

// A new UID gets a fresh state, so the previous account's month cannot flash
// on screen while the new account's preferences are loading.
class _UserSummary extends StatefulWidget {
  const _UserSummary({
    super.key,
    required this.userId,
    required this.preferences,
  });

  final String userId;
  final SummaryPreferences preferences;

  @override
  State<_UserSummary> createState() => _UserSummaryState();
}

class _UserSummaryState extends State<_UserSummary> {
  DateTime? _month;
  bool _loadingMonth = true;
  bool _savingMonth = false;
  bool _monthLoadFailed = false;
  bool _monthSaveFailed = false;

  bool get _isCurrent =>
      mounted && context.read<ExpenseProvider>().userId == widget.userId;

  @override
  void initState() {
    super.initState();
    _loadMonth();
  }

  Future<void> _loadMonth() async {
    if (!_isCurrent) return;
    setState(() {
      _loadingMonth = true;
      _monthLoadFailed = false;
    });
    try {
      final month = await widget.preferences.load(widget.userId);
      if (!_isCurrent) return;
      setState(() => _month = month);
    } catch (_) {
      if (!_isCurrent) return;
      setState(() => _monthLoadFailed = true);
    } finally {
      if (_isCurrent) setState(() => _loadingMonth = false);
    }
  }

  Future<void> _changeMonth(DateTime month) async {
    if (!_isCurrent || _savingMonth) return;
    setState(() {
      _savingMonth = true;
      _monthSaveFailed = false;
    });
    try {
      await widget.preferences.save(widget.userId, month);
      if (!_isCurrent) return;
      setState(() => _month = month);
    } catch (_) {
      if (!_isCurrent) return;
      setState(() => _monthSaveFailed = true);
    } finally {
      if (_isCurrent) setState(() => _savingMonth = false);
    }
  }

  Widget _errorView(String message, VoidCallback retry) => Center(
    child: Padding(
      padding: const EdgeInsets.all(AppTheme.pagePadding),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(message, textAlign: TextAlign.center),
          const SizedBox(height: AppTheme.mediumSpacing),
          FilledButton(onPressed: retry, child: const Text('Retry')),
        ],
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<ExpenseProvider>();
    if (provider.userId != widget.userId ||
        provider.isLoading ||
        _loadingMonth) {
      return const Center(child: CircularProgressIndicator());
    }
    if (provider.errorMessage != null) {
      return _errorView(provider.errorMessage!, provider.load);
    }
    final month = _month;
    if (_monthLoadFailed || month == null) {
      return _errorView('Could not load the selected month.', _loadMonth);
    }
    final summary = MonthlySummary(provider.expenses, month);
    final maxCategory = summary.categoryTotals.values.fold<double>(
      0,
      (max, value) => value > max ? value : max,
    );
    final theme = Theme.of(context);

    return ListView(
      padding: const EdgeInsets.all(AppTheme.pagePadding),
      children: [
        IgnorePointer(
          ignoring: _savingMonth,
          child: MonthSelector(month: month, onChanged: _changeMonth),
        ),
        if (_savingMonth) const LinearProgressIndicator(),
        if (_monthSaveFailed)
          Padding(
            padding: const EdgeInsets.only(top: AppTheme.smallSpacing),
            child: Text(
              'Could not save the selected month. Please try again.',
              style: TextStyle(color: theme.colorScheme.error),
            ),
          ),
        const SizedBox(height: AppTheme.pagePadding),
        MonthlyTotalCard(total: summary.total),
        const SizedBox(height: AppTheme.sectionSpacing),
        Text('Spending by category', style: theme.textTheme.titleLarge),
        const SizedBox(height: AppTheme.mediumSpacing),
        if (summary.total == 0)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: AppTheme.mediumSpacing),
            child: Text('No expenses recorded for this month.'),
          ),
        for (final category in Category.values)
          Padding(
            padding: const EdgeInsets.symmetric(
              vertical: AppTheme.smallSpacing,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: AppTheme.smallSpacing,
                  runSpacing: AppTheme.smallSpacing,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Icon(categoryIcons[category], size: 20),
                    Text(category.name),
                    MoneyText(summary.categoryTotals[category]!),
                  ],
                ),
                if (maxCategory > 0) ...[
                  const SizedBox(height: AppTheme.smallSpacing),
                  LinearProgressIndicator(
                    value: summary.categoryTotals[category]! / maxCategory,
                    semanticsLabel:
                        '${category.name} share of the largest category',
                    minHeight: 10,
                    borderRadius: BorderRadius.circular(8),
                  ),
                ],
              ],
            ),
          ),
      ],
    );
  }
}
