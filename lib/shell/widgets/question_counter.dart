import 'package:flutter/material.dart';

/// "Question 7 of 20".
///
/// Display only — it does not decide when to advance. In Who Am I? and
/// 20 Questions the group answers out loud and a human decides what counted as
/// a question; the app is a tally, not a referee. Keeping the increment
/// external is what makes that possible.
class QuestionCounter extends StatelessWidget {
  final int current;
  final int? total;
  final String noun;

  const QuestionCounter({
    super.key,
    required this.current,
    this.total,
    this.noun = 'Question',
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final text = total == null ? '$noun $current' : '$noun $current of $total';

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: BoxDecoration(
        color: scheme.secondaryContainer,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        text,
        style: theme.textTheme.labelLarge?.copyWith(
          color: scheme.onSecondaryContainer,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}
