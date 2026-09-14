import 'package:flutter/material.dart';

import '../../theme.dart';

/// The handover gate between two players' turns.
///
/// Without this the next person sees the previous person's screen for the
/// half-second it takes to look down. It's a small screen that does a lot of
/// work in a pass-and-play game: nothing sensitive is on display until the
/// named player confirms the phone is actually in their hands.
class PassPhoneGate extends StatelessWidget {
  final String toPlayerName;
  final VoidCallback onReady;
  final String? subtitle;

  const PassPhoneGate({
    super.key,
    required this.toPlayerName,
    required this.onReady,
    this.subtitle,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 18, 24, 24),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.fromLTRB(22, 24, 22, 26),
            decoration: BoxDecoration(
              color: AppTheme.panel.withOpacity(0.9),
              borderRadius: BorderRadius.circular(26),
              border: Border.all(color: AppTheme.ink.withOpacity(0.28)),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.45),
                  offset: const Offset(5, 7),
                  blurRadius: 0,
                ),
              ],
            ),
            child: Column(
              children: [
                Container(
                  width: 94,
                  height: 94,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: const LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [AppTheme.cyan, AppTheme.lime],
                    ),
                    border: Border.all(color: AppTheme.ink, width: 3),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withOpacity(0.48),
                        offset: const Offset(4, 5),
                        blurRadius: 0,
                      ),
                    ],
                  ),
                  child: const Icon(
                    Icons.phone_android_rounded,
                    size: 52,
                    color: AppTheme.night,
                  ),
                ),
                const SizedBox(height: 22),
                Text(
                  'PASS YOUR PHONE',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w900,
                    shadows: const [
                      Shadow(color: Colors.black, offset: Offset(2, 3)),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  toPlayerName.toUpperCase(),
                  textAlign: TextAlign.center,
                  style: theme.textTheme.displaySmall?.copyWith(
                    color: AppTheme.ctaFill,
                    fontWeight: FontWeight.w900,
                    height: .88,
                    shadows: const [
                      Shadow(color: Colors.black, offset: Offset(3, 4)),
                    ],
                  ),
                ),
                if (subtitle != null) ...[
                  const SizedBox(height: 18),
                  Text(
                    subtitle!,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodyLarge?.copyWith(
                      color: AppTheme.ink.withOpacity(.82),
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 22),
          FilledButton(
            onPressed: onReady,
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(64),
              textStyle: const TextStyle(
                fontFamily: 'Bungee',
                fontSize: 19,
                fontWeight: FontWeight.w900,
              ),
            ),
            child: Text("I'M $toPlayerName".toUpperCase()),
          ),
        ],
      ),
    );
  }
}
