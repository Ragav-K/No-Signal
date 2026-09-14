// PURE DART. No Flutter imports.
import 'dart:math';

/// Four-character room codes, built to be read out loud across a noisy room.
///
/// The alphabet is the whole point. Every excluded character is one that gets
/// misheard or mistyped when someone shouts it over music:
///
///  * **O and 0** — indistinguishable in most fonts, and people say "oh" for
///    both.
///  * **I and 1** — same problem, worse on a phone keypad.
///
/// That leaves 24 letters and 8 digits: 32 symbols, 32⁴ = 1,048,576 codes.
/// Collisions do not matter anyway — two rooms only clash if they're within
/// Bluetooth range of each other at the same moment, and the odds of that in a
/// hostel corridor are negligible.
class RoomCode {
  /// Ambiguous characters are absent, not merely discouraged.
  static const alphabet = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';

  static const length = 4;

  /// A fresh code. Pass [random] in tests to make it deterministic.
  static String generate([Random? random]) {
    final rng = random ?? Random.secure();
    return String.fromCharCodes([
      for (var i = 0; i < length; i++)
        alphabet.codeUnitAt(rng.nextInt(alphabet.length)),
    ]);
  }

  /// Tidy up what somebody typed: trim, upper-case, drop punctuation.
  ///
  /// Note what this deliberately does *not* do: silently rewrite `O` to `0` or
  /// `I` to `1`. Neither character can appear in a real code, so a code
  /// containing one is simply wrong, and guessing what the person meant risks
  /// dropping them into the wrong room. A clear "no such room" is better.
  ///
  /// The exclusions do their real work at the *other* end — the code shown on
  /// the host's screen can never contain an ambiguous character in the first
  /// place, so there is nothing to mishear.
  static String normalise(String input) =>
      input.trim().toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]'), '');

  /// Whether [input] could be a real code. Cheap client-side check so the join
  /// button can stay disabled until there's something worth trying.
  static bool isWellFormed(String input) {
    final cleaned = normalise(input);
    if (cleaned.length != length) return false;
    return cleaned.split('').every(alphabet.contains);
  }
}
