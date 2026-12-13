import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:ginata_app/services/api_service.dart';
import 'package:ginata_app/services/auth_service.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  test('offline sign-in gives actionable connection guidance', () async {
    final original = AuthService.client;
    addTearDown(() => AuthService.client = original);
    AuthService.client = MockClient((_) async {
      throw http.ClientException('Offline');
    });
    final result = await AuthService.login('person@example.invalid', 'fixture');
    expect(result['success'], isFalse);
    expect(result['message'], contains('Check your internet connection'));
    expect(result['message'], isNot(contains('web app')));
  });

  for (final upload in [false, true]) {
    final label = upload ? 'upload' : 'property request';
    testWidgets('$label times out while waiting for headers', (tester) async {
      final original = ApiService.client;
      addTearDown(() => ApiService.client = original);
      final pending = Completer<http.Response>();
      var attempts = 0;
      ApiService.client = MockClient((_) {
        attempts++;
        return pending.future;
      });
      final result = upload
          ? ApiService.uploadImage([1], 'photo.jpg')
          : ApiService.fetchProperties();
      Object? failure;
      unawaited(
        result.then<void>(
          (_) {},
          onError: (Object error) {
            failure = error;
          },
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(seconds: 60));
      expect(failure, isA<ApiException>());
      expect(attempts, 1);
      pending.complete(http.Response('[]', 200));
      await tester.pump();
    });
  }
}
