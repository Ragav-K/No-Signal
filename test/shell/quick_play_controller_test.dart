import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:no_signal/shell/quick_play_controller.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('adding and removing a game updates the Quick Play selection', () async {
    final controller = QuickPlayController();
    await controller.init();

    await controller.toggle('uno');
    expect(controller.contains('uno'), isTrue);

    await controller.toggle('uno');
    expect(controller.contains('uno'), isFalse);
  });

  test('saved Quick Play games survive controller recreation', () async {
    final first = QuickPlayController();
    await first.init();
    await first.toggle('ludo');
    await first.toggle('charades');

    final restored = QuickPlayController();
    await restored.init();

    expect(restored.gameIds, {'ludo', 'charades'});
  });
}
