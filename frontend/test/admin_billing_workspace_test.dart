import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ginata_app/screens/admin_billing_workspace.dart';
import 'package:ginata_app/services/api_service.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  testWidgets(
    'billing requires a reason and updates only the selected organisation',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final previous = ApiService.client;
      final mutations = <Map<String, dynamic>>[];
      var plan = 'pro';
      var changed = 0;
      ApiService.client = MockClient((request) async {
        expect(
          request.url.path,
          '/api/v1/admin/organizations/test-org/billing',
        );
        if (request.method == 'POST') {
          final payload = jsonDecode(request.body) as Map<String, dynamic>;
          mutations.add(payload);
          plan = payload['action'] == 'cancel_now'
              ? 'starter'
              : payload['plan'] as String;
        }
        return http.Response(
          jsonEncode({
            'organization_name': 'Acacia Stays',
            'revision': 'revision-${mutations.length}',
            'subscription': {
              'plan': plan,
              'status': 'active',
              'auto_renew': false,
            },
            'can_cancel_now': plan != 'starter',
            'history': [
              if (mutations.isNotEmpty)
                {
                  'action': 'admin_${mutations.last['action']}',
                  'actor_name': 'Test admin',
                  'reason': mutations.last['reason'],
                },
            ],
          }),
          200,
        );
      });
      addTearDown(() {
        ApiService.client.close();
        ApiService.client = previous;
      });

      await tester.pumpWidget(
        MaterialApp(
          home: AdminBillingWorkspace(
            organizationId: 'test-org',
            onChanged: () => changed++,
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Grant or extend access'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save billing change'));
      await tester.pumpAndSettle();
      expect(find.text('Enter at least three characters.'), findsOneWidget);
      expect(mutations, isEmpty);

      await tester.tap(find.text('Pro').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Premium').last);
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byType(TextFormField),
        'Requested an upgrade',
      );
      await tester.tap(find.text('Save billing change'));
      await tester.pumpAndSettle();
      expect(mutations.single, {
        'reason': 'Requested an upgrade',
        'plan': 'premium',
        'days': 30,
        'action': 'grant_access',
        'revision': 'revision-0',
      });

      await tester.tap(find.text('End paid access now'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byType(TextFormField),
        'Requested cancellation',
      );
      await tester.tap(find.text('Confirm cancellation'));
      await tester.pumpAndSettle();
      expect(mutations.last, {
        'reason': 'Requested cancellation',
        'action': 'cancel_now',
        'revision': 'revision-1',
      });
      expect(find.text('Starter'), findsOneWidget);
      expect(find.text('End paid access now'), findsNothing);
      expect(changed, 2);
      expect(tester.takeException(), isNull);
    },
  );
}
