import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ginata_app/screens/team_tasks_screen.dart';
import 'package:ginata_app/services/api_service.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

http.Response _json(Object data) => http.Response(jsonEncode(data), 200,
  headers: {'content-type': 'application/json'});

void main() {
  testWidgets('staff can open scheduled work and send a task message', (tester) async {
    final previous = ApiService.client;
    final messages = <Map<String, String>>[];
    final mock = MockClient((request) async {
      if (request.url.path.endsWith('/tasks')) {
        return _json([{'id': 'task-1', 'title': 'Prepare villa', 'status': 'open',
          'property_name': 'Garden Villa', 'due_date': '2026-12-14'}]);
      }
      if (request.url.path.endsWith('/tasks/task-1/messages')) {
        if (request.method == 'POST') {
          final payload = jsonDecode(request.body) as Map;
          final entry = {'body': payload['body'] as String, 'author_name': 'Staff'};
          messages.add(entry);
          return _json(entry);
        }
        return _json(messages);
      }
      return http.Response('Unexpected request', 400);
    });
    ApiService.client = mock;
    addTearDown(() { ApiService.client = previous; mock.close(); });
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(const MaterialApp(home: TeamTasksScreen(staff: true)));
    await tester.pumpAndSettle();
    expect(find.text('My tasks'), findsOneWidget);
    expect(find.textContaining('2026-12-14'), findsOneWidget);
    expect(find.byTooltip('Add task'), findsNothing);
    await tester.tap(find.text('Prepare villa'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Clean and ready');
    await tester.pump();
    await tester.tap(find.text('Send'));
    await tester.pumpAndSettle();
    expect(find.text('Clean and ready'), findsOneWidget);
    expect(messages.single['author_name'], 'Staff');
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
