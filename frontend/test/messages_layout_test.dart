import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ginata_app/screens/messages_screen.dart';
import 'package:ginata_app/services/api_service.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  for (final mode in Brightness.values) {
    testWidgets('Guest replies fit narrow screens in $mode', (tester) async {
      tester.view.physicalSize = const Size(320, 680);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final old = ApiService.client;
      addTearDown(() => ApiService.client = old);
      ApiService.client = MockClient(
        (_) async => http.Response(
          jsonEncode([
            {
              'id': 'demo',
              'title': 'Welcome to Garden House in Nairobi',
              'category': 'whatsapp',
              'body': 'Welcome {{guest}}!',
              'use_count': 1234,
            },
          ]),
          200,
        ),
      );
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(brightness: mode),
          home: const MessagesScreen(),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Personalise'), findsOneWidget);
      expect(find.byTooltip('Copy'), findsOneWidget);
      expect(find.byTooltip('Edit'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.enterText(find.byType(TextField), 'missing');
      await tester.pumpAndSettle();
      tester.view.physicalSize = const Size(740, 360);
      tester.view.viewInsets = const FakeViewPadding(bottom: 200);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('missing'), findsOneWidget);
      tester.view.resetViewInsets();
      tester.view.physicalSize = const Size(320, 680);
      await tester.pumpAndSettle();
      expect(find.text('Clear filters'), findsOneWidget);
      await tester.tap(find.text('Clear filters'));
      await tester.pumpAndSettle();
      expect(find.text('Personalise'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    });
  }
}
