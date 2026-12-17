import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ginata_app/screens/notification_styles.dart';
import 'package:ginata_app/widgets/ginata_notice.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('All ten previews rotate, replay and save locally', (t) async {
    SharedPreferences.setMockInitialValues({});
    addTearDown(t.view.reset);
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(390, 844);
    await t.pumpWidget(
      const MaterialApp(home: NotificationStyles(standalone: true)),
    );
    expect(NoticeStyle.values.length, 10);
    for (final style in NoticeStyle.values) {
      final tile = find.text(style.label);
      await t.scrollUntilVisible(
        tile,
        80,
        scrollable: find.descendant(
          of: find.byType(GridView),
          matching: find.byType(Scrollable),
        ),
      );
      await t.ensureVisible(tile);
      await t.pumpAndSettle();
      await t.tap(tile);
      await t.pump(const Duration(milliseconds: 320));
      expect(t.widget<GinataNotice>(find.byType(GinataNotice)).preview, style);
      expect(t.takeException(), isNull);
    }
    for (final size in [
      const Size(844, 390),
      const Size(320, 640),
      const Size(1280, 800),
    ]) {
      t.view.physicalSize = size;
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      expect(find.text('Use Firefly'), findsOneWidget);
    }
    await t.tap(find.byTooltip('Dismiss notification'));
    await t.pumpAndSettle();
    await t.tap(find.text('Replay'));
    await t.pumpAndSettle();
    await t.tap(find.text('Use Firefly'));
    await t.pumpAndSettle();
    NoticePreference.current.value = NoticeStyle.forest;
    await NoticePreference.load();
    expect(NoticePreference.current.value, NoticeStyle.ember);
  });
}
