import 'package:flutter/material.dart' show ChangeNotifier, ThemeMode;
import 'package:shared_preferences/shared_preferences.dart';

/// Appearance is a device preference and remains available when signed out.
class AppearanceProvider extends ChangeNotifier {
  AppearanceProvider({Future<SharedPreferences> Function()? preferencesLoader})
    : _preferencesLoader = preferencesLoader ?? SharedPreferences.getInstance;

  static const storageKey = 'appearance.themeMode';
  final Future<SharedPreferences> Function() _preferencesLoader;
  ThemeMode _mode = ThemeMode.system;
  bool _busy = false;
  bool _disposed = false;
  String? _errorMessage;

  ThemeMode get mode => _mode;
  bool get isBusy => _busy;
  String? get errorMessage => _errorMessage;

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  Future<void> load() async {
    if (_busy || _disposed) return;
    _busy = true;
    _errorMessage = null;
    _notify();
    try {
      final preferences = await _preferencesLoader();
      await preferences.reload();
      final value = preferences.getString(storageKey);
      final matches = ThemeMode.values.where((mode) => mode.name == value);
      if (value != null && matches.isEmpty) {
        throw const FormatException('Unknown appearance preference.');
      }
      _mode = value == null ? ThemeMode.system : matches.single;
    } catch (_) {
      _errorMessage = 'Could not restore appearance. Please retry.';
    } finally {
      _busy = false;
      _notify();
    }
  }

  Future<void> setMode(ThemeMode mode) async {
    if (_busy || _disposed) return;
    _busy = true;
    _errorMessage = null;
    _notify();
    try {
      final preferences = await _preferencesLoader();
      try {
        if (!await preferences.setString(storageKey, mode.name)) {
          throw StateError('Appearance was not saved.');
        }
      } catch (_) {
        await preferences.reload();
        rethrow;
      }
      _mode = mode;
    } catch (_) {
      _errorMessage = 'Could not save appearance. Please try again.';
    } finally {
      _busy = false;
      _notify();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
