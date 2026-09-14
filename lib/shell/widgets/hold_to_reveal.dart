import 'dart:async';

import 'package:flutter/material.dart';

import '../../theme.dart';

/// Who must *not* see the content.
///
/// This mirrors the `hideFrom: 'chosenPlayer' | 'everyoneElse'` flag from the
/// spec. It doesn't change the mechanics of revealing — it changes the warning
/// copy and who the widget names as permitted, which is the part that actually
/// prevents a misread when the phone is being handed over.
enum HideFrom {
  /// One singled-out player is the one kept in the dark; everybody else may
  /// look. Who Am I? — the guesser must not see their own word.
  chosenPlayer,

  /// Exactly one player may look and the rest of the table must not.
  /// Imposter, Spyfall, 20 Questions — the word is for the holder alone.
  everyoneElse,
}

/// Press and hold to see a secret. Never a tap.
///
/// The no-tap rule is the whole point. A phone travelling around a circle gets
/// brushed, fumbled and set down on tables. A tap-to-toggle reveal will
/// eventually expose the imposter's word to the wrong person and quietly ruin
/// the round — and nobody will know why the game felt off. Requiring a
/// sustained hold means the secret is visible only while someone is
/// deliberately holding the phone and looking at it, and it vanishes the
/// instant they let go.
///
/// Two further guards on top of that:
///  * a short arm delay, so a brush or an accidental grab doesn't reveal;
///  * the content is never in the widget tree while hidden, so it can't be
///    caught by a screenshot, an accessibility scrape, or a rogue rebuild.
class HoldToReveal extends StatefulWidget {
  /// The secret. Built lazily and only while actually revealed.
  final WidgetBuilder builder;

  final HideFrom hideFrom;

  /// The player the phone is currently with — the one named in the prompt.
  final String viewerName;

  /// How long the press must be sustained before the secret appears.
  final Duration armDelay;

  final VoidCallback? onRevealed;
  final VoidCallback? onHidden;

  const HoldToReveal({
    super.key,
    required this.builder,
    required this.hideFrom,
    required this.viewerName,
    this.armDelay = const Duration(milliseconds: 220),
    this.onRevealed,
    this.onHidden,
  });

  @override
  State<HoldToReveal> createState() => _HoldToRevealState();
}

class _HoldToRevealState extends State<HoldToReveal> {
  bool _revealed = false;
  bool _pressing = false;
  Timer? _armTimer;

  @override
  void dispose() {
    _armTimer?.cancel();
    super.dispose();
  }

  void _onDown() {
    setState(() => _pressing = true);
    _armTimer?.cancel();
    _armTimer = Timer(widget.armDelay, () {
      if (!mounted || !_pressing) return;
      setState(() => _revealed = true);
      widget.onRevealed?.call();
    });
  }

  void _onUp() {
    _armTimer?.cancel();
    if (!mounted) return;
    final wasRevealed = _revealed;
    setState(() {
      _pressing = false;
      _revealed = false;
    });
    if (wasRevealed) widget.onHidden?.call();
  }

  /// The instruction shown while hidden. The wording differs by [HideFrom]
  /// because the social situation differs: in one case the phone is being
  /// guarded *from* one person, in the other it's being guarded *by* one.
  String get _prompt => switch (widget.hideFrom) {
    HideFrom.everyoneElse => 'Hold to reveal',
    HideFrom.chosenPlayer => 'Hold to reveal',
  };

  String get _audienceLine => switch (widget.hideFrom) {
    // Dart note: `switch` used as an *expression* (Dart 3). It returns a
    // value, so there's no `break` and no uninitialised variable. Because
    // HideFrom is an enum the compiler checks every case is covered.
    HideFrom.everyoneElse => 'Only ${widget.viewerName} should look',
    HideFrom.chosenPlayer => 'Everyone except ${widget.viewerName} can look',
  };

  @override
  Widget build(BuildContext context) {
    return Semantics(
      // Screen readers must not narrate a secret that isn't revealed.
      label: _revealed ? null : 'Hidden content. $_audienceLine. $_prompt.',
      excludeSemantics: !_revealed,
      child: Listener(
        onPointerDown: (_) => _onDown(),
        onPointerUp: (_) => _onUp(),
        onPointerCancel: (_) => _onUp(),
        behavior: HitTestBehavior.opaque,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 140),
          curve: Curves.easeOut,
          constraints: const BoxConstraints(minHeight: 260),
          decoration: BoxDecoration(
            color: _revealed ? AppTheme.ink : AppTheme.panel,
            borderRadius: BorderRadius.circular(26),
            border: Border.all(
              color: _revealed
                  ? AppTheme.ctaFill
                  : AppTheme.ink.withOpacity(.3),
              width: _revealed ? 3 : 1.4,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.5),
                offset: const Offset(5, 7),
                blurRadius: 0,
              ),
            ],
          ),
          padding: const EdgeInsets.all(24),
          child: Center(
            // Only build the secret when it should be on screen. While hidden
            // it does not exist in the tree at all.
            child: _revealed
                ? widget.builder(context)
                : _CoveredFace(
                    prompt: _prompt,
                    audienceLine: _audienceLine,
                    pressing: _pressing,
                  ),
          ),
        ),
      ),
    );
  }
}

class _CoveredFace extends StatelessWidget {
  final String prompt;
  final String audienceLine;
  final bool pressing;

  const _CoveredFace({
    required this.prompt,
    required this.audienceLine,
    required this.pressing,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        AnimatedScale(
          scale: pressing ? 0.88 : 1.0,
          duration: const Duration(milliseconds: 140),
          child: Container(
            width: 86,
            height: 86,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: pressing ? AppTheme.ctaFill : AppTheme.panelLight,
              border: Border.all(
                color: AppTheme.ink.withOpacity(.36),
                width: 2,
              ),
            ),
            child: Icon(
              pressing ? Icons.visibility : Icons.visibility_off_outlined,
              size: 46,
              color: AppTheme.ink,
            ),
          ),
        ),
        const SizedBox(height: 20),
        Text(
          prompt,
          style: theme.textTheme.titleLarge?.copyWith(
            fontWeight: FontWeight.w900,
            color: AppTheme.ink,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          audienceLine,
          textAlign: TextAlign.center,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: AppTheme.ink.withOpacity(.78),
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 16),
        Text(
          pressing ? 'Keep holding…' : 'Tap will not work',
          style: theme.textTheme.labelSmall?.copyWith(
            color: AppTheme.cyan,
            fontWeight: FontWeight.w900,
            letterSpacing: 0.4,
          ),
        ),
      ],
    );
  }
}
