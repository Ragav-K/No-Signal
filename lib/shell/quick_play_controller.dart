import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Stores the games the player pinned to Quick Play on this device.
class QuickPlayController extends ChangeNotifier {
  static const _storageKey = 'quick_play_game_ids';

  final Set<String> _gameIds = {};

  Set<String> get gameIds => Set.unmodifiable(_gameIds);

  bool contains(String gameId) => _gameIds.contains(gameId);

  Future<void> init() async {
    final preferences = await SharedPreferences.getInstance();
    _gameIds
      ..clear()
      ..addAll(preferences.getStringList(_storageKey) ?? const []);
  }

  Future<void> toggle(String gameId) async {
    if (!_gameIds.remove(gameId)) {
      _gameIds.add(gameId);
    }
    notifyListeners();

    final preferences = await SharedPreferences.getInstance();
    await preferences.setStringList(_storageKey, _gameIds.toList());
  }
}
