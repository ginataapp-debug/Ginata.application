import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ginata_app/services/api_service.dart';
import 'package:ginata_app/widgets/guest_checkin_share.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  testWidgets('copy check-in opens the guest page, not the JSON endpoint', (
    tester,
  ) async {
    final previous = ApiService.client;
    final client = MockClient((request) async {
      expect(request.method, 'POST');
      expect(request.url.path, endsWith('/reservations/stay/guest-form'));
      return http.Response(
        '{"token":"sample-token","guest_name":"Guest"}',
        200,
      );
    });
    ApiService.client = client;
    String? copied;
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') copied = call.arguments['text'];
      return null;
    });
    addTearDown(() {
      messenger.setMockMethodCallHandler(SystemChannels.platform, null);
      ApiService.client = previous;
      client.close();
    });
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => shareCheckIn(context, 'stay'),
              child: const Text('Share'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Share'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Copy link'));
    await tester.pumpAndSettle();
    expect(copied, '${ApiService.baseUrl}/public/forms/sample-token/fill');
  });
}
