import 'dart:async';

import 'package:expense_tracker/providers/appearance_provider.dart';
import 'package:expense_tracker/theme/app_theme.dart';
import 'package:expense_tracker/widgets/settings/appearance_settings.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class AppearancePreferences implements SharedPreferences {
  String? saved;
  bool fail = false;
  @override
  Future<void> reload() async {}
  @override
  String? getString(String key) => saved;
  @override
  Future<bool> setString(String key, String value) async {
    if (fail) return false;
    saved = value;
    return true;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Widget appearanceApp(AppearanceProvider appearance) =>
    ChangeNotifierProvider.value(
      value: appearance,
      child: Consumer<AppearanceProvider>(
        builder: (context, state, _) => MaterialApp(
          theme: AppTheme.light,
          darkTheme: AppTheme.dark,
          themeMode: state.mode,
          home: const Scaffold(
            body: SingleChildScrollView(child: AppearanceSettings()),
          ),
        ),
      ),
    );

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test(
    'defaults to system and restores a saved mode in a fresh provider',
    () async {
      final provider = AppearanceProvider();
      addTearDown(provider.dispose);
      await provider.load();
      expect(provider.mode, ThemeMode.system);
      await provider.setMode(ThemeMode.dark);
      final restored = AppearanceProvider();
      addTearDown(restored.dispose);
      await restored.load();
      expect(restored.mode, ThemeMode.dark);
      expect(restored.errorMessage, isNull);
    },
  );

  test('invalid saved mode reports an error without overwriting it', () async {
    SharedPreferences.setMockInitialValues({
      AppearanceProvider.storageKey: 'invalid',
    });
    final provider = AppearanceProvider();
    addTearDown(provider.dispose);
    await provider.load();
    expect(provider.mode, ThemeMode.system);
    expect(provider.errorMessage, isNotNull);
    expect(
      (await SharedPreferences.getInstance()).getString(
        AppearanceProvider.storageKey,
      ),
      'invalid',
    );
    await provider.setMode(ThemeMode.light);
    expect(provider.errorMessage, isNull);
    expect(provider.mode, ThemeMode.light);
  });

  test('failed save keeps the previous mode and supports retry', () async {
    final prefs = AppearancePreferences();
    final provider = AppearanceProvider(preferencesLoader: () async => prefs);
    addTearDown(provider.dispose);
    await provider.load();
    await provider.setMode(ThemeMode.light);
    prefs.fail = true;
    await provider.setMode(ThemeMode.dark);
    expect(provider.mode, ThemeMode.light);
    expect(prefs.saved, 'light');
    expect(provider.errorMessage, isNotNull);
    prefs.fail = false;
    await provider.setMode(ThemeMode.dark);
    expect(provider.mode, ThemeMode.dark);
    expect(provider.errorMessage, isNull);
  });

  testWidgets('changes the app brightness and follows system appearance', (
    tester,
  ) async {
    final provider = AppearanceProvider();
    addTearDown(provider.dispose);
    await provider.load();
    await tester.pumpWidget(appearanceApp(provider));
    await tester.tap(find.byType(DropdownButton<ThemeMode>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Dark').last);
    await tester.pumpAndSettle();
    expect(
      Theme.of(tester.element(find.byType(AppearanceSettings))).brightness,
      Brightness.dark,
    );
    await provider.setMode(ThemeMode.system);
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.light;
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    await tester.pumpAndSettle();
    expect(
      Theme.of(tester.element(find.byType(AppearanceSettings))).brightness,
      Brightness.light,
    );
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    await tester.pumpAndSettle();
    expect(
      Theme.of(tester.element(find.byType(AppearanceSettings))).brightness,
      Brightness.dark,
    );
  });

  testWidgets('disables selection while a preference is loading', (
    tester,
  ) async {
    final gate = Completer<SharedPreferences>();
    final provider = AppearanceProvider(preferencesLoader: () => gate.future);
    addTearDown(provider.dispose);
    final loading = provider.load();
    await tester.pumpWidget(appearanceApp(provider));
    expect(
      tester
          .widget<DropdownButton<ThemeMode>>(
            find.byType(DropdownButton<ThemeMode>),
          )
          .onChanged,
      isNull,
    );
    gate.complete(AppearancePreferences());
    await loading;
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<DropdownButton<ThemeMode>>(
            find.byType(DropdownButton<ThemeMode>),
          )
          .onChanged,
      isNotNull,
    );
  });

  for (final mode in [ThemeMode.light, ThemeMode.dark]) {
    testWidgets('appearance fits a narrow screen in $mode', (tester) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final provider = AppearanceProvider();
      addTearDown(provider.dispose);
      await provider.setMode(mode);
      await tester.pumpWidget(appearanceApp(provider));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  }
}
