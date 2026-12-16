import 'dart:convert';
import 'dart:typed_data';
import 'package:file_picker/file_picker.dart';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ginata_app/screens/team_workspace_screen.dart';
import 'package:ginata_app/services/api_service.dart';
import 'package:ginata_app/theme/ginata_theme.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

final class _Picked extends PlatformFile {
  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
  _Picked(this.size, this.chunks);
  final int? size;
  final List<int> chunks;
  int reads = 0;
  @override
  int? lengthSync() => size;
  @override
  Stream<Uint8List> readAsByteStream() async* {
    for (final n in chunks) {
      reads++;
      yield Uint8List(n);
    }
  }
}

void main() {
  test('Task photos bound memory even when size metadata is missing', () async {
    const max = 5 * 1024 * 1024;
    final oversized = _Picked(max + 1, [1]);
    await expectLater(readTaskPhoto(oversized), throwsFormatException);
    expect(oversized.reads, 0);
    final unknown = _Picked(null, [max, 1, 1]);
    await expectLater(readTaskPhoto(unknown), throwsFormatException);
    expect(unknown.reads, 2);
    await expectLater(readTaskPhoto(_Picked(null, [])), throwsFormatException);
    expect((await readTaskPhoto(_Picked(max, [max - 1, 1]))).length, max);
  });
  testWidgets(
    'staff can start work, save a checklist, and mark a property ready',
    (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final task = <String, dynamic>{
        'id': 'task',
        'staff_id': 'worker',
        'property_id': 'property',
        'property_name': 'Acacia House',
        'title': 'Turn over Acacia House',
        'kind': 'cleaning',
        'status': 'open',
        'due_date': '2026-12-12',
        'available': true,
        'checklist': {'linens': 'Change linens and towels'},
        'checked': <String>[],
      };
      var revoked = false;
      final messages = <dynamic>[
        {
          'id': 'sample',
          'has_photo': true,
          'author_name': 'Host',
          'body': 'Task photo',
        },
      ];
      final previousClient = ApiService.client;
      final client = MockClient((request) async {
        if (request.url.path.endsWith('/tasks/task/messages')) {
          if (revoked) return http.Response('{}', 403);
          if (request.method == 'POST') {
            messages.add({...jsonDecode(request.body) as Map, 'mine': true});
            return http.Response(jsonEncode(messages.last), 201);
          }
          return http.Response(jsonEncode(messages), 200);
        }
        if (request.method == 'PATCH') {
          expect(request.url.path, endsWith('/team/my-work/task'));
          final update = jsonDecode(request.body) as Map<String, dynamic>;
          if (update.containsKey('status')) task['status'] = update['status'];
          if (update['check_item'] != null) {
            final checked = (task['checked'] as List).toSet();
            if (update['checked'] == true) {
              checked.add(update['check_item']);
            } else {
              checked.remove(update['check_item']);
            }
            task['checked'] = checked.toList();
          }
        }
        return http.Response(
          jsonEncode({
            'date': '2026-12-12',
            'can_work': true,
            'properties': [
              {'id': 'property', 'name': 'Acacia House'},
            ],
            'tasks': [task],
          }),
          200,
        );
      });
      ApiService.client = client;
      addTearDown(() {
        ApiService.client = previousClient;
        client.close();
      });

      await tester.pumpWidget(
        MaterialApp(
          theme: buildGinataTheme(),
          home: TeamWorkspaceScreen(onSignOut: () async {}),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('My work today'), findsOneWidget);
      expect(find.text('Team operations'), findsNothing);
      await tester.tap(find.text('Task messages'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Attach photo'), findsOneWidget);
      expect(find.text('View photo'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'Ready for inspection');
      await tester.pump();
      await tester.tap(find.text('Send'));
      await tester.pumpAndSettle();
      expect(find.text('You'), findsOneWidget);
      expect(find.text('Ready for inspection'), findsOneWidget);
      revoked = true;
      await tester.enterText(find.byType(TextField), 'Private draft');
      await tester.pump();
      await tester.tap(find.text('Send'));
      await tester.pumpAndSettle();
      expect(find.text('Conversation unavailable'), findsOneWidget);
      expect(find.text('Private draft'), findsNothing);
      expect(find.text('Ready for inspection'), findsNothing);
      expect(find.text('View photo'), findsNothing);
      await tester.tap(find.text('Close'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Start task'));
      await tester.pumpAndSettle();
      final markReady = find.widgetWithText(FilledButton, 'Mark ready');
      expect(tester.widget<FilledButton>(markReady).onPressed, isNull);
      await tester.tap(find.text('Change linens and towels'));
      await tester.pumpAndSettle();
      expect(tester.widget<FilledButton>(markReady).onPressed, isNotNull);
      await tester.tap(markReady);
      await tester.pumpAndSettle();
      expect(task['status'], 'done');
      expect(find.text('Completed work'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
  testWidgets('owner must confirm before creating upcoming turnover tasks', (
    tester,
  ) async {
    var requests = 0;
    final previousClient = ApiService.client;
    final client = MockClient((request) async {
      if (request.method == 'POST') {
        expect(request.url.path, endsWith('/team/turnovers/backfill'));
        requests++;
        return http.Response('{"created":1}', 200);
      }
      return http.Response('{"members":[],"properties":[],"tasks":[]}', 200);
    });
    ApiService.client = client;
    addTearDown(() {
      ApiService.client = previousClient;
      client.close();
    });

    await tester.pumpWidget(const MaterialApp(home: TeamWorkspaceScreen()));
    await tester.pumpAndSettle();
    final action = find.text('Create upcoming turnover tasks');
    await tester.tap(action);
    await tester.pumpAndSettle();
    expect(requests, 0);
    await tester.tap(find.text('Back'));
    await tester.pumpAndSettle();
    expect(requests, 0);

    await tester.tap(action);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Create tasks'));
    await tester.pumpAndSettle();
    expect(requests, 1);
    expect(find.text('Created 1 turnover task.'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
