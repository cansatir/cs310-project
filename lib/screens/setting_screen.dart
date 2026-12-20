import 'package:expense_tracker/providers/expense_provider.dart';
import 'package:expense_tracker/providers/session_provider.dart';
import 'package:expense_tracker/screens/auth/change_password_screen.dart';
import 'package:expense_tracker/settings/currency_preferences.dart';
import 'package:expense_tracker/theme/app_theme.dart';
import 'package:expense_tracker/widgets/settings/appearance_settings.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

class SettingScreen extends StatefulWidget {
  const SettingScreen({super.key});

  @override
  State<SettingScreen> createState() => _SettingScreenState();
}

class _SettingScreenState extends State<SettingScreen> {
  bool _saving = false;
  bool _signingOut = false;

  Future<void> _signOut() async {
    setState(() => _signingOut = true);
    try {
      await context.read<SessionProvider>().signOut();
    } catch (_) {
      if (!mounted) return;
      setState(() => _signingOut = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not sign out. Please try again.')),
      );
    }
  }

  bool _canChange(ExpenseProvider expenses) =>
      CurrencyPreferences.userId != null &&
      expenses.userId == CurrencyPreferences.userId &&
      !expenses.isLoading &&
      expenses.loadError == null &&
      expenses.expenses.isEmpty;

  Future<void> _selectCurrency(ExpenseCurrency currency) async {
    final expenses = context.read<ExpenseProvider>();
    if (_saving ||
        !_canChange(expenses) ||
        currency == CurrencyPreferences.current.value) {
      return;
    }

    final uid = CurrencyPreferences.userId;
    setState(() => _saving = true);
    try {
      await CurrencyPreferences.save(currency);
    } catch (_) {
      if (!mounted || uid != CurrencyPreferences.userId) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Could not save the currency. Try again.'),
        ),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _retryCurrency() async {
    try {
      await CurrencyPreferences.load();
    } catch (_) {
      // The load status displays the retry action again.
    }
  }

  Widget _currencyChoices(ExpenseProvider expenses) {
    return ValueListenableBuilder<CurrencyLoadStatus>(
      valueListenable: CurrencyPreferences.status,
      builder: (context, status, _) {
        if (status == CurrencyLoadStatus.signedOut) {
          return const Text('Sign in to set your currency.');
        }
        if (status == CurrencyLoadStatus.error) {
          return OutlinedButton(
            onPressed: _retryCurrency,
            child: const Text('Could not load currency. Retry'),
          );
        }
        if (status == CurrencyLoadStatus.loading ||
            expenses.userId != CurrencyPreferences.userId ||
            expenses.isLoading) {
          return const LinearProgressIndicator(
            semanticsLabel: 'Loading currency settings',
          );
        }
        if (expenses.loadError != null) {
          return const Text(
            'Currency is locked until your expenses can be loaded.',
          );
        }
        final locked = expenses.expenses.isNotEmpty;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ValueListenableBuilder<ExpenseCurrency>(
              valueListenable: CurrencyPreferences.current,
              builder: (context, selected, _) => Wrap(
                spacing: 8,
                runSpacing: 4,
                children: [
                  for (final currency in ExpenseCurrency.values)
                    ChoiceChip(
                      label: Text(currency.code),
                      selected: selected == currency,
                      onSelected: locked || _saving
                          ? null
                          : (_) => _selectCurrency(currency),
                    ),
                ],
              ),
            ),
            if (_saving)
              const LinearProgressIndicator(
                semanticsLabel: 'Saving currency preference',
              ),
            if (locked)
              const Text(
                'Currency is locked while expenses exist so previously entered '
                'amounts keep their original currency.',
              ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final expenses = context.watch<ExpenseProvider>();
    final user = context.watch<SessionProvider?>()?.user;
    final theme = AppTheme.withTypography(Theme.of(context));

    return Theme(
      data: theme,
      child: Scaffold(
        appBar: AppBar(title: const Text('Settings')),
        body: ListView(
          padding: const EdgeInsets.all(AppTheme.pagePadding),
          children: [
            if (user != null) ...[
              Text('Account', style: theme.textTheme.titleLarge),
              Card(
                child: Column(
                  children: [
                    ListTile(
                      leading: const Icon(Icons.account_circle_outlined),
                      title: Text(user.displayName ?? 'SpendWise account'),
                      subtitle: user.email == null ? null : Text(user.email!),
                    ),
                    ListTile(
                      leading: const Icon(Icons.lock_outline),
                      title: const Text('Change password'),
                      trailing: const Icon(Icons.chevron_right),
                      enabled: !_signingOut && user.email != null,
                      onTap: () => Navigator.of(context).push<void>(
                        MaterialPageRoute(
                          builder: (_) =>
                              ChangePasswordScreen(userId: user.uid),
                        ),
                      ),
                    ),
                    ListTile(
                      leading: const Icon(Icons.logout),
                      title: const Text('Sign out'),
                      enabled: !_signingOut,
                      onTap: _signOut,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AppTheme.sectionSpacing),
            ],
            const AppearanceSettings(),
            const SizedBox(height: AppTheme.sectionSpacing),
            Text('Currency', style: theme.textTheme.titleLarge),
            const SizedBox(height: 12),
            _currencyChoices(expenses),
            const SizedBox(height: AppTheme.sectionSpacing),
            Text('About', style: theme.textTheme.titleLarge),
            const SizedBox(height: 12),
            const ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Image(
                image: AssetImage('assets/images/spendwise_mark.png'),
                width: 48,
                height: 48,
              ),
              title: Text('SpendWise'),
              subtitle: Text('Track your expenses and see where you spend.'),
            ),
            const SizedBox(height: 12),
            const _AboutImage(),
          ],
        ),
      ),
    );
  }
}

class _AboutImage extends StatelessWidget {
  const _AboutImage();

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 64,
      width: 64,
      child: Image.network(
        'https://cdn.jsdelivr.net/gh/twitter/twemoji@14.0.2/assets/72x72/1f4ca.png',
        semanticLabel: 'Spending chart illustration',
        frameBuilder: (context, child, frame, wasSynchronouslyLoaded) {
          if (wasSynchronouslyLoaded || frame != null) return child;
          return const Center(
            child: CircularProgressIndicator(
              semanticsLabel: 'Loading chart illustration',
            ),
          );
        },
        errorBuilder: (context, error, stackTrace) => Icon(
          Icons.broken_image_outlined,
          color: AppTheme.secondaryTextColor(Theme.of(context)),
          semanticLabel: 'Chart illustration unavailable',
        ),
      ),
    );
  }
}
