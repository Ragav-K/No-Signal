// PURE DART. No Flutter imports allowed in `lib/core/`.
// See `test/core/purity_test.dart`, which fails the build if that slips.

/// A player's stable identity for one session.
///
/// Dart note: `typedef` here is just an alias — `PlayerId` *is* `String` at
/// runtime, so there's no wrapper cost. It buys readability in signatures like
/// `Map<PlayerId, int>` (obviously scores-by-player) instead of
/// `Map<String, int>` (scores by... what?).
typedef PlayerId = String;

/// A person at the table.
///
/// Immutable on purpose. Every game state transition produces a *new* state
/// rather than mutating the old one, which is what makes `applyMove` safe to
/// call speculatively — the host can validate a move without corrupting
/// anything if it turns out to be illegal.
class Player {
  final PlayerId id;
  final String name;

  /// Dart note: a `const` constructor means the compiler can canonicalise
  /// instances built from compile-time constants — two `const Player(...)`
  /// with identical args are literally the same object in memory.
  const Player({required this.id, required this.name});

  /// Dart note: `copyWith` is the idiomatic stand-in for object spread.
  /// The `??` is null-coalescing, same as in TypeScript: "use the new value
  /// if one was given, otherwise keep the old one".
  Player copyWith({String? name}) => Player(id: id, name: name ?? this.name);

  Map<String, Object?> toJson() => {'id': id, 'name': name};

  /// Dart note: a `factory` constructor doesn't have to create a fresh
  /// instance — it can return a cached one or a subclass. Here it's used
  /// simply because the body needs statements before constructing.
  factory Player.fromJson(Map<String, Object?> json) =>
      Player(id: json['id']! as PlayerId, name: json['name']! as String);

  /// Identity is the id alone. Two players may share a display name
  /// ("there are two Sams here") and must still be distinct.
  @override
  bool operator ==(Object other) =>
      identical(this, other) || (other is Player && other.id == id);

  @override
  int get hashCode => id.hashCode;

  @override
  String toString() => 'Player($id, $name)';
}
