import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ginata_app/screens/server_unavailable_screen.dart';
import 'package:ginata_app/screens/login_screen.dart';
import 'package:ginata_app/services/auth_service.dart';
import 'package:ginata_app/theme/ginata_ui.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  for (final size in [const Size(320, 640), const Size(740, 320)]) {
    testWidgets('Reconnect stays usable at $size', (t) async {
      t.view.physicalSize = size;
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final wait = Completer<void>();
      var calls = 0;
      await t.pumpWidget(MaterialApp(
        theme: ThemeData.dark(),
        home: MediaQuery(
          data: MediaQueryData(size: size, textScaler: const TextScaler.linear(1.4)),
          child: ServerUnavailableScreen(
            onRetry: () { calls++; return wait.future; },
            onSignOut: () => fail('Unexpected sign out'),
          ),
        ),
      ));
      await t.ensureVisible(find.text('Try again'));
      await t.tap(find.text('Try again'));
      await t.pump();
      expect(find.text('Connecting'), findsOneWidget);
      expect(calls, 1);
      wait.completeError(Exception('private server error'));
      await t.pumpAndSettle();
      expect(find.text('Try again'), findsOneWidget);
      expect(find.textContaining('private'), findsNothing);
      expect(t.takeException(), isNull);
      await t.pumpWidget(MaterialApp(home: Scaffold(body: GErrorState(
        message: 'SocketException private host', onRetry: () => calls++,
      ))));
      expect(find.textContaining('private'), findsNothing);
      await t.tap(find.text('Retry'));
      expect(calls, 2);
      expect(t.takeException(), isNull);
    });
  }
  testWidgets('Changing email removes obsolete reset code', (t) async {
    final old = AuthService.client;
    addTearDown(() => AuthService.client = old);
    AuthService.client = MockClient((req) async => http.Response('{"success":true}', 200));
    await t.pumpWidget(const MaterialApp(home: Scaffold(body: PasswordResetDialog(initialEmail: 'test@example.com'))));
    await t.tap(find.text('Send code'));
    await t.pumpAndSettle();
    expect(find.text('Resend code'), findsOneWidget);
    await t.enterText(find.byType(TextField).first, 'new@example.com');
    await t.pumpAndSettle();
    expect(find.text('Send code'), findsOneWidget);
    expect(find.byType(TextField), findsOneWidget);
    expect(t.takeException(), isNull);
  });
}
