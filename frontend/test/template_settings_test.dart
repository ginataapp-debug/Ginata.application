import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ginata_app/screens/template_settings_screen.dart';
import 'package:ginata_app/screens/organization_settings_screen.dart';
import 'package:ginata_app/services/auth_service.dart';
import 'package:ginata_app/services/api_service.dart';
import 'package:ginata_app/theme/ginata_theme.dart';
import 'package:ginata_app/widgets/document_paper.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

http.Response _json(Object body, [int status = 200]) => http.Response(
      jsonEncode(body),
      status,
      headers: {'content-type': 'application/json'},
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const secureStorageChannel = MethodChannel('plugins.it_nomads.com/flutter_secure_storage');

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    AuthService.client = http.Client();
    ApiService.authToken = 'host-token';
  });

  tearDown(() {
    ApiService.client.close();
    AuthService.client.close();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(secureStorageChannel, null);
  });

  testWidgets('brand settings load, preview, save, and expose password security', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final requests = <http.Request>[];
    final passwordRequests = <http.Request>[];
    ApiService.client = MockClient((request) async {
      requests.add(request);
      if (request.url.path.endsWith('/organization')) {
        if (request.method == 'GET') {
          return _json({
            'id': 'org-test',
            'name': 'Garden Estates',
            'email': 'host@example.com',
            'phone': '+254700000000',
            'address': 'Karen Road',
            'city': 'Nairobi',
            'country': 'Kenya',
            'currency': 'KES',
          });
        }
        return _json(jsonDecode(request.body) as Map<String, dynamic>);
      }
      if (request.url.path.endsWith('/templates')) {
        return _json([
          {
            'id': 'template-1',
            'name': 'Default',
            'layout_style': 'minimalist_luxury',
            'font_family': 'Plus Jakarta Sans',
            'primary_color': '#003329',
            'secondary_color': '#466557',
            'payment_instructions': 'Pay by M-Pesa',
            'tax_notes': 'Tax included as applicable',
            'footer_text': 'Thank you for staying.',
            'header_text': 'Garden Estates',
            'is_default': true,
          }
        ]);
      }
      if (request.url.path.endsWith('/templates/template-1')) {
        return _json(jsonDecode(request.body) as Map<String, dynamic>);
      }
      return _json({'detail': 'Not found'}, 404);
    });
    final previousAuthClient = AuthService.client;
    final authClient = MockClient((request) async {
      passwordRequests.add(request);
      return _json({'success': true, 'message': 'Password changed.'});
    });
    AuthService.client = authClient;
    addTearDown(() {
      authClient.close();
      AuthService.client = previousAuthClient;
    });

    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(secureStorageChannel, (call) async {
      if (call.method == 'read' && call.arguments['key'] == 'auth_token') return 'host-token';
      return null;
    });

    await tester.pumpWidget(MaterialApp(
      theme: buildGinataTheme(),
      home: const TemplateSettingsScreen(),
    ));
    await tester.pumpAndSettle();

    expect(find.text('Profile & brand'), findsOneWidget);
    expect(find.text('Add your business logo'), findsOneWidget);
    expect(find.text('Edit business identity'), findsOneWidget);
    expect(find.text('Garden Estates'), findsWidgets);

    Future<void> scrollToVisible(Finder target) async {
      for (var attempt = 0;
          attempt < 20 && target.hitTestable().evaluate().isEmpty;
          attempt++) {
        await tester.drag(find.byType(ListView).first, const Offset(0, -180));
        await tester.pumpAndSettle();
      }
      expect(target.hitTestable(), findsOneWidget);
    }

    await tester.tap(find.text('Preview'));
    await tester.pumpAndSettle();
    for (final width in [320.0, 374.0, 390.0, 768.0, 1280.0]) {
      tester.view.physicalSize = Size(width, 734);
      await tester.pumpAndSettle();
      expect(find.text('Preview invoice PDF'), findsOneWidget);
      expect(find.text('Preview receipt PDF'), findsOneWidget);
    }
    tester.view.physicalSize = const Size(390, 844);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Brand'));
    await tester.pumpAndSettle();
    final preset = find.text('Midnight & Brass');
    await scrollToVisible(preset);
    Color? sampleInk(String name) => tester.widget<Text>(find.descendant(
      of: find.byKey(ValueKey('sample-$name')), matching: find.text(name),
    )).style?.color;
    expect(sampleInk('Invoice'), const Color(0xff003329));
    await tester.tap(preset);
    await tester.pumpAndSettle();
    expect(sampleInk('Invoice'), const Color(0xff101828));
    expect(sampleInk('Receipt'), const Color(0xff101828));
    expect(find.text('#101828  /  #B89758'), findsOneWidget);
    expect(find.textContaining('Pale colours'), findsOneWidget);
    await tester.tap(find.text('Profile'));
    await tester.pumpAndSettle();
    final businessName = find.byWidgetPredicate((widget) =>
      widget is TextField && widget.decoration?.labelText == 'Business name *');
    await scrollToVisible(businessName);
    await tester.enterText(businessName, 'My guest house');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Preview'));
    await tester.pumpAndSettle();
    expect(find.text('My guest house'), findsWidgets);
    await tester.tap(find.text('Receipt'));
    await tester.pumpAndSettle();
    final paper = tester.widget<DocumentPaper>(find.byType(DocumentPaper));
    expect(paper.receipt, isTrue);
    expect(paper.template['secondary_color'], '#B89758');
    expect(find.text('Amount received'), findsOneWidget);
    await tester.tap(find.text('Profile'));
    await tester.pumpAndSettle();
    await tester.enterText(businessName, 'My edited guest house');
    await scrollToVisible(find.text('Change password'));
    expect(find.text('Change password'), findsOneWidget);
    await tester.tap(find.text('Change password'));
    await tester.pumpAndSettle();

    Future<void> enterPasswordField(String label, String value) async {
      final field = find.byWidgetPredicate(
        (widget) =>
            widget is TextField && widget.decoration?.labelText == label,
      );
      await tester.enterText(field, value);
    }

    await enterPasswordField('Current password', 'old-password');
    await enterPasswordField('New password', 'a-strong-password');
    await enterPasswordField('Confirm new password', 'a-strong-password');
    await tester.tap(find.text('Update password'));
    await tester.pumpAndSettle();
    expect(passwordRequests, hasLength(1));
    expect(passwordRequests.single.url.path, '/api/v1/auth/password/change');
    expect(passwordRequests.single.headers['authorization'], 'Bearer host-token');
    expect(
      jsonDecode(passwordRequests.single.body),
      {'current_password': 'old-password', 'new_password': 'a-strong-password'},
    );
    expect(find.text('Password updated. Other sessions have been signed out.'), findsOneWidget);

    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    final organizationSave = requests.firstWhere(
      (request) => request.method == 'PATCH' && request.url.path.endsWith('/organization'),
    );
    final templateSave = requests.firstWhere(
      (request) => request.method == 'PATCH' && request.url.path.endsWith('/templates/template-1'),
    );
    final savedTemplate = jsonDecode(templateSave.body) as Map<String, dynamic>;
    expect(savedTemplate['primary_color'], '#101828');
    expect(savedTemplate['secondary_color'], '#B89758');
    expect(jsonDecode(organizationSave.body), {'name': 'My edited guest house'});
    expect(savedTemplate['header_text'], 'My edited guest house');
    expect(tester.takeException(), isNull);
  });

  testWidgets('business preferences do not overwrite the host profile', (t) async {
    t.view.physicalSize = const Size(320, 734);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    Map? patch;
    ApiService.client = MockClient((r) async {
      if (r.method == 'PATCH') patch = jsonDecode(r.body);
      if (r.url.path.endsWith('branding')) return _json({'entitlements': {}});
      return _json({'name': 'Garden', 'email':'host@example.com', 'currency':'KES'});
    });
    await t.pumpWidget(MaterialApp(theme:buildGinataTheme(), home:const OrganizationSettingsScreen()));
    await t.pumpAndSettle();
    final save = find.text('Save business details');
    for (var attempt = 0; attempt < 10 && save.hitTestable().evaluate().isEmpty; attempt++) {
      await t.drag(find.byType(ListView).first, const Offset(0, -200));
      await t.pumpAndSettle();
    }
    expect(save.hitTestable(), findsOneWidget);
    await t.pumpAndSettle();
    await t.tap(save);
    await t.pumpAndSettle();
    expect(patch?['currency'], 'KES');
    expect(patch!.containsKey('name'), isFalse);
    expect(patch!.containsKey('email'), isFalse);
    await t.tap(find.text('Account'));
    await t.pumpAndSettle();
    final download = find.text('Download my account data');
    for (var i = 0; i < 14 && download.hitTestable().evaluate().isEmpty; i++) {
      await t.drag(find.byType(ListView).first, const Offset(0, -180));
      await t.pumpAndSettle();
    }
    expect(download.hitTestable(), findsOneWidget);
    expect(t.takeException(), isNull);
    await t.tap(find.text('Identity'));
    await t.pumpAndSettle();
    expect(find.text('Brand colour'), findsOneWidget);
  });

  testWidgets('design-only saves preserve cleared notes and skip profile writes', (tester) async {
    final writes = <http.Request>[];
    ApiService.client = MockClient((request) async {
      if (request.method != 'GET') {
        writes.add(request);
        return _json({});
      }
      if (request.url.path.endsWith('/organization')) {
        return _json({'name': 'Garden Estates'});
      }
      return _json([{
        'id': 'plain',
        'is_default': true,
        'footer_text': '',
        'tax_notes': '',
      }]);
    });
    await tester.pumpWidget(MaterialApp(
      theme: buildGinataTheme(), home: const TemplateSettingsScreen(),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Preview'));
    await tester.pumpAndSettle();
    expect(find.textContaining('0.00% VAT'), findsNothing);
    expect(find.textContaining('Tax amounts are itemized'), findsNothing);
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(writes, hasLength(1));
    expect(writes.single.url.path, endsWith('/templates/plain'));
    final saved = jsonDecode(writes.single.body);
    expect(saved['tax_notes'], '');
    expect(saved['footer_text'], '');
  });

  testWidgets('settings show a retry state instead of hiding backend errors', (tester) async {
    ApiService.client = MockClient((request) async => _json({'detail': 'Server unavailable'}, 503));
    await tester.pumpWidget(const MaterialApp(home: TemplateSettingsScreen()));
    await tester.pumpAndSettle();

    expect(find.text('Could not load your settings.'), findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);
    final button = find.ancestor(of: find.text('Save'), matching: find.bySubtype<ElevatedButton>());
    expect(tester.widget<ElevatedButton>(button).onPressed, isNull);
    expect(tester.takeException(), isNull);
  });
}
