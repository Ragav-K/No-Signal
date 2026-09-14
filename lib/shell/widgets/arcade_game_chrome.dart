import 'dart:math';

import 'package:flutter/material.dart';

import '../../theme.dart';

class ArcadeGameScaffold extends StatelessWidget {
  final String title;
  final Widget child;
  final VoidCallback onClose;
  final List<Widget> actions;
  final bool closeIsBack;

  const ArcadeGameScaffold({
    super.key,
    required this.title,
    required this.child,
    required this.onClose,
    this.actions = const [],
    this.closeIsBack = false,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: DecoratedBox(
        decoration: BoxDecoration(
          gradient: AppTheme.screenGradient(),
          image: DecorationImage(
            image: const AssetImage('assets/images/games/party_game.png'),
            fit: BoxFit.cover,
            opacity: 0.055,
            colorFilter: ColorFilter.mode(
              AppTheme.night.withOpacity(0.65),
              BlendMode.darken,
            ),
          ),
        ),
        child: SafeArea(
          child: Stack(
            children: [
              const Positioned.fill(child: _ConfettiField()),
              Column(
                children: [
                  ArcadeGameHeader(
                    title: title,
                    onClose: onClose,
                    actions: actions,
                    closeIsBack: closeIsBack,
                  ),
                  Expanded(child: child),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class ArcadeGameHeader extends StatelessWidget {
  final String title;
  final VoidCallback onClose;
  final List<Widget> actions;
  final bool closeIsBack;

  const ArcadeGameHeader({
    super.key,
    required this.title,
    required this.onClose,
    this.actions = const [],
    this.closeIsBack = false,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
      child: Row(
        children: [
          ArcadeIconButton(
            icon: closeIsBack ? Icons.arrow_back_rounded : Icons.close_rounded,
            onPressed: onClose,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  title.toUpperCase(),
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                    fontWeight: FontWeight.w900,
                    height: 0.86,
                    fontSize: title.length > 12 ? 30 : 38,
                    shadows: const [
                      Shadow(
                        color: AppTheme.wordmarkShadow,
                        offset: Offset(3, 3),
                        blurRadius: 0,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 6),
                const _Squiggle(width: 102),
              ],
            ),
          ),
          const SizedBox(width: 10),
          if (actions.isEmpty)
            ArcadeIconButton(icon: Icons.help_outline_rounded, onPressed: () {})
          else
            ...actions,
        ],
      ),
    );
  }
}

class _Squiggle extends StatelessWidget {
  final double width;

  const _Squiggle({required this.width});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: width,
      height: 8,
      child: CustomPaint(painter: _SquigglePainter()),
    );
  }
}

class _SquigglePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()..moveTo(0, size.height * .5);
    final segment = size.width / 5;
    for (var i = 0; i < 5; i++) {
      final x = segment * i;
      path.cubicTo(
        x + segment * .28,
        0,
        x + segment * .72,
        size.height,
        x + segment,
        size.height * .5,
      );
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = AppTheme.ctaFill
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class ArcadeIconButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback? onPressed;

  const ArcadeIconButton({
    super.key,
    required this.icon,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    return IconButton.filledTonal(
      onPressed: onPressed,
      icon: Icon(icon),
      style: IconButton.styleFrom(
        backgroundColor: AppTheme.panelLight.withOpacity(0.72),
        foregroundColor: AppTheme.ink,
        side: BorderSide(color: AppTheme.ink.withOpacity(0.3)),
      ),
    );
  }
}

class ArcadeStatusPill extends StatelessWidget {
  final String label;
  final Color color;
  final IconData? icon;

  const ArcadeStatusPill({
    super.key,
    required this.label,
    this.color = AppTheme.cyan,
    this.icon,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [color.withOpacity(0.34), AppTheme.panel.withOpacity(0.88)],
        ),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withOpacity(0.85), width: 1.8),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.42),
            offset: const Offset(3, 4),
            blurRadius: 0,
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 18, color: color),
            const SizedBox(width: 7),
          ],
          Text(
            label,
            style: TextStyle(
              color: AppTheme.ink,
              fontWeight: FontWeight.w900,
              shadows: const [
                Shadow(color: Colors.black, offset: Offset(1, 1)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class ArcadePanel extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;

  const ArcadePanel({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: AppTheme.panel.withOpacity(0.88),
        borderRadius: BorderRadius.circular(AppTheme.cornerRadius),
        border: Border.all(color: AppTheme.ink.withOpacity(0.24), width: 1.4),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.38),
            offset: const Offset(3, 4),
            blurRadius: 0,
          ),
        ],
      ),
      child: child,
    );
  }
}

class _ConfettiField extends StatelessWidget {
  const _ConfettiField();

  @override
  Widget build(BuildContext context) =>
      CustomPaint(painter: _ConfettiPainter());
}

class _ConfettiPainter extends CustomPainter {
  static const _colors = [
    AppTheme.ctaFill,
    AppTheme.cyan,
    AppTheme.lime,
    AppTheme.hueClassic,
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..strokeCap = StrokeCap.round;
    for (var i = 0; i < 32; i++) {
      final x = ((i * 83) % max(size.width.toInt(), 1)).toDouble();
      final y = ((i * 131) % max(size.height.toInt(), 1)).toDouble();
      paint
        ..color = _colors[i % _colors.length].withOpacity(0.58)
        ..strokeWidth = i.isEven ? 4 : 3;
      if (i % 3 == 0) {
        canvas.drawLine(Offset(x, y), Offset(x + 10, y + 8), paint);
      } else {
        canvas.drawCircle(Offset(x, y), i.isEven ? 2.5 : 1.8, paint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
