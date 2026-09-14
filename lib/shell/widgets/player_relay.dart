import 'package:flutter/material.dart';

import '../../core/player.dart';
import 'pass_phone.dart';

/// Hand the phone to one player, let them do something private, repeat.
///
/// Extracted in Step 3, as flagged at the end of Step 2. By then the same
/// pattern existed four times — Imposter's reveal loop and vote loop, and both
/// again in Spyfall — and every copy carried the same two pieces of bookkeeping:
/// a `_handoverConfirmed` flag, and remembering to reset it when the next
/// player's turn began. Forgetting that reset shows the next person the
/// previous person's screen, which is the exact failure the gate exists to
/// prevent.
///
/// So the reset isn't left to the caller. [didUpdateWidget] watches the player
/// id and re-arms the gate automatically whenever the phone changes hands.
///
/// Deliberately *not* extracted in Step 2: with only two uses I couldn't tell
/// which parts were essential and which were Imposter-specific. Guessing the
/// shape after two uses tends to produce an abstraction you fight later.
class PlayerRelay extends StatefulWidget {
  /// Whoever should be holding the phone right now.
  final Player player;

  /// Shown on the handover gate — usually progress, e.g. "3 of 6 have voted".
  final String? subtitle;

  /// The private screen, built only after this player confirms they have the
  /// phone.
  final Widget Function(BuildContext context, Player player) builder;

  const PlayerRelay({
    super.key,
    required this.player,
    required this.builder,
    this.subtitle,
  });

  @override
  State<PlayerRelay> createState() => _PlayerRelayState();
}

class _PlayerRelayState extends State<PlayerRelay> {
  bool _confirmed = false;

  @override
  void didUpdateWidget(PlayerRelay oldWidget) {
    super.didUpdateWidget(oldWidget);
    // The phone moved to someone new — close the curtain again.
    //
    // Dart note: `didUpdateWidget` fires when the parent rebuilds this widget
    // with new arguments. Because Flutter reuses the State object across
    // rebuilds, `_confirmed` would otherwise survive into the next player's
    // turn. This is the classic stale-state trap in Flutter and the reason
    // this whole widget exists.
    if (oldWidget.player.id != widget.player.id) {
      _confirmed = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_confirmed) {
      return PassPhoneGate(
        toPlayerName: widget.player.name,
        subtitle: widget.subtitle,
        onReady: () => setState(() => _confirmed = true),
      );
    }
    return widget.builder(context, widget.player);
  }
}
