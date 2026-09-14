import 'game_module.dart';

/// The list of installed games.
///
/// This is the *only* place that knows the full set. Adding a game means
/// importing its module and adding it to `_modules`. Removing one means
/// deleting a line. No other file changes.
class GameRegistry {
  GameRegistry(this._modules);

  final List<GameModule> _modules;

  List<GameModule> get all => List.unmodifiable(_modules);

  GameModule? byId(String id) {
    for (final m in _modules) {
      if (m.id == id) return m;
    }
    return null;
  }

  /// Games that can start with the current roster, in registry order.
  List<GameModule> playableWith(int playerCount) =>
      _modules.where((m) => m.blockedReason(playerCount) == null).toList();
}
