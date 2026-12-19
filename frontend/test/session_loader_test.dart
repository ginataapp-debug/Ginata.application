import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ginata_app/screens/session_loader.dart';

void main() {
  for (final size in [const Size(320, 600), const Size(600, 280)]) {
    testWidgets('Shows slow connection feedback at $size', (tester) async {
      await tester.binding.setSurfaceSize(size);
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData.dark(),
          home: const MediaQuery(
            data: MediaQueryData(textScaler: TextScaler.linear(2)),
            child: SessionLoader(),
          ),
        ),
      );
      expect(find.textContaining('Checking your session'), findsOneWidget);
      await tester.pump(const Duration(seconds: 6));
      expect(find.textContaining('continue automatically'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    });
  }

  testWidgets('Quick launch cancels the delayed message', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: SessionLoader()));
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 7));
    expect(tester.takeException(), isNull);
  });
}
