import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ginata_app/screens/invoice_studio_screen.dart';
import 'package:ginata_app/services/api_service.dart';
import 'package:ginata_app/services/workspace_updates.dart';
import 'package:ginata_app/theme/ginata_theme.dart';
import 'package:ginata_app/widgets/document_paper.dart';
import 'package:ginata_app/widgets/ginata_nav_shell.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  for (final width in [320.0, 390.0, 768.0, 1280.0]) {
    testWidgets(
      'studio style follows workspace and stays with its document at $width',
      (t) async {
        final old = ApiService.client;
        final token = ApiService.authToken;
        addTearDown(() async {
          ApiService.client = old;
          ApiService.authToken = token;
          t.view.resetPhysicalSize();
          t.view.resetDevicePixelRatio();
        });
        t.view.devicePixelRatio = 1;
        t.view.physicalSize = Size(width, 732);
        String layout = 'classic_monograph';
        final sent = <Map<String, dynamic>>[];
        ApiService.authToken = 'fixture';
        ApiService.client = MockClient((req) async {
          if (req.method == 'POST') {
            sent.add(jsonDecode(req.body));
            return http.Response('{"detail":"Offline"}', 503);
          }
          final path = req.url.path;
          final data = path.endsWith('/templates')
              ? [
                  {'layout_style': 'minimalist_luxury'},
                  {
                    'layout_style': layout,
                    'is_default': true,
                    'footer_text': 'A guest note',
                  },
                ]
              : path.endsWith('/organization')
              ? {'name': 'Amber Lodge'}
              : [
                  for (final id in ['A', 'B'])
                    {
                      'id': id,
                      'invoice_number': 'INV-$id',
                      'receipt_number': 'REC-$id',
                      'currency': 'KES',
                      'status': 'draft',
                      'grand_total': 15000,
                      'amount_received': 12000,
                      'issue_date': '2026-12-01',
                      'receipt_date': '2026-12-01',
                      'billing_name': 'Alex',
                      'issued_to_name': 'Alex',
                    },
                ];
          return http.Response(
            jsonEncode(data),
            200,
            headers: {'content-type': 'application/json'},
          );
        });
        await t.pumpWidget(
          MaterialApp(
            theme: buildGinataTheme(),
            home: width == 390
                ? const GinataNavShell(
                    screens: {'/invoices': InvoiceStudioScreen()},
                    currentRoute: '/invoices',
                    child: InvoiceStudioScreen(),
                  )
                : MediaQuery(
                    data: MediaQueryData(
                      size: Size(width, 732),
                      textScaler: TextScaler.linear(width == 320 ? 1.35 : 1),
                    ),
                    child: const InvoiceStudioScreen(),
                  ),
          ),
        );
        await t.pumpAndSettle();
        expect(find.byType(InvoiceStudioScreen), findsOneWidget);
        expect(t.takeException(), isNull);
        Future<void> tap(Finder target) async {
          await t.tap(target.first);
          await t.pumpAndSettle();
          expect(t.takeException(), isNull);
        }

        Future<void> choose(String id) async {
          await tap(find.byType(DocumentStylePicker));
          final tile = find.byKey(ValueKey('style-$id'));
          await t.ensureVisible(tile);
          await t.pumpAndSettle();
          await tap(tile);
        }

        DocumentPaper paper() =>
            t.widget<DocumentPaper>(find.byType(DocumentPaper));
        if (width < 720) await tap(find.text('INV-A'));
        expect(paper().layout, 'classic_monograph');
        expect(find.text('A guest note'), findsOneWidget);
        await choose('modern_corporate');
        expect(paper().layout, 'modern_corporate');
        if (width == 390) {
          for (final w in [1220.0, 390.0]) {
            t.view.physicalSize = Size(w, 732);
            await t.pumpAndSettle();
            expect(paper().layout, 'modern_corporate');
            expect(t.takeException(), isNull);
          }
        }
        layout = 'minimalist_luxury';
        WorkspaceUpdates.signal();
        await t.pumpAndSettle();
        expect(paper().layout, 'modern_corporate');
        expect(sent, isEmpty);
        await tap(find.textContaining('PDF'));
        expect(sent.last['layout_style'], 'modern_corporate');
        await t.pump(const Duration(seconds: 5));
        await t.pumpAndSettle();
        if (width < 720) await tap(find.byTooltip('Documents'));
        await tap(find.text('INV-B'));
        expect(paper().layout, 'minimalist_luxury');
        if (width < 720) await tap(find.byTooltip('Documents'));
        await tap(find.text('Receipts (2)'));
        if (width < 720) await tap(find.text('REC-A'));
        expect(paper().receipt, isTrue);
        await choose('classic_monograph');
        await tap(find.textContaining('PDF'));
        expect(sent.last['layout_style'], 'classic_monograph');
        await t.pump(const Duration(seconds: 5));
        await t.pumpAndSettle();
        await choose('');
        expect(paper().layout, 'minimalist_luxury');
        expect(t.takeException(), isNull);
      },
    );
  }
}
