import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ginata_app/screens/workspace_tour.dart';

void main() {
  for (final staff in [false, true]) {
    testWidgets('${staff ? 'Staff desktop' : 'Host phone'} tour completes', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = staff ? const Size(1280, 800) : const Size(360, 640);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(body: Builder(builder: (context) => TextButton(
          onPressed: () => showWorkspaceTour(context, staff: staff),
          child: const Text('Open guide'),
        ))),
      ));
      await tester.tap(find.text('Open guide'));
      await tester.pumpAndSettle();
      expect(find.text(staff ? 'Set up your account' : 'Set up your business'), findsOneWidget);
      for (var step = 1; step < (staff ? 3 : 5); step++) {
        await tester.tap(find.text('Next'));
        await tester.pumpAndSettle();
      }
      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }
}
