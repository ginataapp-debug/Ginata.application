import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ginata_app/screens/property_wizard_screen.dart';
import 'package:ginata_app/services/api_service.dart';
import 'package:ginata_app/theme/ginata_theme.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  late List<http.Request> requests;

  setUp(() {
    requests = [];
    final originalClient = ApiService.client;
    final client = MockClient((request) async {
      requests.add(request);
      return http.Response(
        '{"id":"property-1","slug":"garden-villa-2"}',
        request.method == 'POST' ? 201 : 200,
      );
    });
    ApiService.client = client;
    addTearDown(() {
      ApiService.client = originalClient;
      client.close();
    });
  });

  for (final width in [320.0, 360.0]) {
    for (final editing in [false, true]) {
      testWidgets('property actions fit at $width editing=$editing', (tester) async {
        tester.view.physicalSize = Size(width, 760);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await openWizard(
          tester,
          theme: buildGinataTheme(),
          property: editing ? {'id': 'p', 'name': 'Garden Villa'} : null,
        );
        final cancel = find.text('Cancel');
        expect(cancel.hitTestable(), findsOneWidget);
        expect(tester.getSize(cancel).height, lessThan(32));
        expect(tester.takeException(), isNull);
      });
    }
  }

  for (final size in [const Size(390, 844), const Size(1440, 900)]) {
    testWidgets(
      'save bar leaves property fields reachable at width ${size.width}',
      (tester) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        await openWizard(tester);

        final nameField = find.widgetWithText(TextField, 'Property name *');
        expect(nameField.hitTestable(), findsOneWidget);
      },
    );
  }

  testWidgets('new property lets the API assign its slug', (tester) async {
    await openWizard(tester);
    await enterField(tester, 'Property name *', 'Garden Villa');
    await enterField(tester, 'Physical address *', 'Garden Lane');
    await enterField(tester, 'Nightly rate (KES) *', '10000');

    await save(tester, 'Create Property');

    final request = requests.single;
    final payload = jsonDecode(request.body) as Map<String, dynamic>;
    expect(request.method, 'POST');
    expect(request.url.path, endsWith('/properties'));
    expect(payload, containsPair('name', 'Garden Villa'));
    expect(payload.containsKey('slug'), isFalse);
    expect(find.text('Open editor'), findsOneWidget);
  });

  testWidgets('renaming a legacy property preserves server-managed fields', (
    tester,
  ) async {
    await openWizard(
      tester,
      property: {
        'id': 'property-1',
        'name': 'Old Name',
        'slug': 'existing-slug',
        'default_nightly_rate': '100.00',
        'currency': 'USD',
        'tax_rate': '0.1600',
        'image_url': '/cover.jpg',
        'airbnb_ical_url': 'https://www.airbnb.com/calendar/ical/test.ics',
      },
    );
    await enterField(tester, 'Property name *', 'Garden Villa');

    await save(tester, 'Save Changes');

    final request = requests.single;
    final payload = jsonDecode(request.body) as Map<String, dynamic>;
    expect(request.method, 'PATCH');
    expect(request.url.path, endsWith('/properties/property-1'));
    expect(payload, containsPair('name', 'Garden Villa'));
    for (final field in [
      'slug',
      'currency',
      'tax_rate',
      'image_url',
      'airbnb_ical_url',
      'address',
      'city',
    ]) {
      expect(payload.containsKey(field), isFalse, reason: field);
    }
    expect(find.text('Open editor'), findsOneWidget);
  });
}

Future<void> openWizard(
  WidgetTester tester, {
  Map<String, dynamic>? property,
  ThemeData? theme,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      theme: theme,
      home: Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => PropertyWizardScreen(property: property),
              ),
            ),
            child: const Text('Open editor'),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('Open editor'));
  await tester.pumpAndSettle();
}

Future<void> enterField(WidgetTester tester, String label, String value) async {
  final field = find.byWidgetPredicate(
    (widget) => widget is TextField && widget.decoration?.labelText == label,
  );
  await tester.ensureVisible(field);
  await tester.enterText(field, value);
  await tester.pump();
}

Future<void> save(WidgetTester tester, String label) async {
  final scaffold = tester.widget<Scaffold>(find.byType(Scaffold));
  final button = find.descendant(
    of: find.byWidget(scaffold.bottomNavigationBar!),
    matching: find.text(label),
  );
  await tester.tap(button);
  await tester.pumpAndSettle();
}
