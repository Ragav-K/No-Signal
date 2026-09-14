import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Architecture rule #1, enforced by the build rather than by memory.
///
/// Game logic must be pure Dart: no widgets, no I/O, no idea how input
/// arrived. That is what lets pass-and-play and networked play share identical
/// logic in Step 9. It is also the kind of rule that quietly rots — someone
/// needs a colour or a `debugPrint`, adds one Flutter import, and six months
/// later the engine can't run in a unit test or on the host's headless path.
///
/// So the rule is a test. If `lib/core/` ever imports Flutter or dart:io,
/// this fails and says why.
void main() {
  test('lib/core contains no Flutter, UI or I/O imports', () {
    final coreDir = Directory('lib/core');
    expect(coreDir.existsSync(), isTrue, reason: 'lib/core should exist');

    final banned = <RegExp, String>{
      RegExp(r'''import\s+['"]package:flutter/'''):
          'Flutter — core must not know about widgets',
      RegExp(r'''import\s+['"]dart:io'''): 'dart:io — core must not do I/O',
      RegExp(r'''import\s+['"]dart:ui'''): 'dart:ui — core must not do UI',
      RegExp(r'''import\s+['"]package:shared_preferences/'''):
          'storage — core must not persist anything',
      RegExp(r'''import\s+['"]package:provider/'''):
          'provider — core must not depend on state plumbing',
    };

    final violations = <String>[];

    for (final entity in coreDir.listSync(recursive: true)) {
      if (entity is! File || !entity.path.endsWith('.dart')) continue;
      final source = entity.readAsStringSync();
      banned.forEach((pattern, why) {
        if (pattern.hasMatch(source)) {
          violations.add('${entity.path}: $why');
        }
      });
    }

    expect(
      violations,
      isEmpty,
      reason: 'Pure-Dart rule broken:\n${violations.join('\n')}',
    );
  });
}
