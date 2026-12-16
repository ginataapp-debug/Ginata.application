import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:ginata_app/services/api_service.dart';
import 'package:ginata_app/screens/invoice_studio_screen.dart';
import 'package:ginata_app/services/workspace_updates.dart';
import 'package:ginata_app/theme/ginata_theme.dart';
import 'package:ginata_app/widgets/document_logo.dart';

void main() {
  for (final width in [320.0, 390.0, 768.0, 1280.0]) {
    for (final receipt in [false, true]) {
      testWidgets(
        'Business logo follows workspace at $width receipt=$receipt',
        (tester) async {
          final oldClient = ApiService.client;
          final oldToken = ApiService.authToken;
          addTearDown(() async {
            ApiService.client = oldClient;
            ApiService.authToken = oldToken;
            await tester.binding.setSurfaceSize(null);
          });
          await tester.binding.setSurfaceSize(Size(width, 850));
          const original = 'https://example.invalid/api/v1/media/original.png';
          String? logo = original;
          ApiService.authToken = 'unit-test';
          ApiService.client = MockClient((request) async {
            final path = request.url.path;
            final data = path.endsWith('/organization')
                ? {
                    'name':
                        'Acacia Gardens Hotel and Luxury Apartments Limited',
                    'email': 'reception@acacia-gardens.example.com',
                    'logo_url': logo,
                  }
                : [
                    {
                      'id': 'detail',
                      'supplier_logo_url': 'expired.png',
                      'invoice_number': 'INV-2026-00028',
                      'receipt_number': 'REC-2026-00028',
                      'issue_date': '2026-12-16',
                      'due_date': '2026-12-20',
                      'receipt_date': '2026-12-16',
                      'status': 'issued',
                      'billing_name': 'Test Guest',
                      'issued_to_name': 'Test Guest',
                      'line_items': [
                        {
                          'description': 'Ocean view suite',
                          'quantity': '2.00',
                          'unit_price': 7500,
                          'total_amount': 15000,
                        },
                      ],
                      'subtotal': 15000,
                      'grand_total': 15000,
                      'amount_received': 15000,
                      'balance_due': 0,
                      'amount_paid': 15000,
                      'currency': 'KES',
                    },
                  ];
            return http.Response(
              jsonEncode(data),
              200,
              headers: {'Content-Type': 'application/json'},
            );
          });
          await tester.pumpWidget(
            MaterialApp(
              theme: buildGinataTheme(),
              home: const InvoiceStudioScreen(),
            ),
          );
          await tester.pumpAndSettle();
          expect(find.byTooltip('Business logo'), findsOneWidget);
          if (receipt) {
            await tester.tap(find.text('Receipts (1)'));
            await tester.pumpAndSettle();
          }
          if (width < 720) {
            await tester.tap(
              find.text(receipt ? 'REC-2026-00028' : 'INV-2026-00028'),
            );
            await tester.pumpAndSettle();
          }
          expect(find.byType(DocumentHeading), findsOneWidget);
          if (!receipt) {
            expect(find.text('Ocean view suite'), findsOneWidget);
            expect(find.text('Taxes'), findsOneWidget);
            if (width <= 390) {
              expect(find.text('Qty'), findsNothing);
              expect(find.textContaining('2.00 × KES'), findsOneWidget);
            } else if (width == 1280) {
              expect(find.text('Qty'), findsOneWidget);
            }
          }
          for (final value in [
            original,
            'https://example.invalid/api/v1/media/replaced.png',
            null,
          ]) {
            logo = value;
            WorkspaceUpdates.signal();
            await tester.pumpAndSettle();
            expect(
              tester.widget<DocumentLogo>(find.byType(DocumentLogo)).logoUrl,
              value,
            );
            final image = find.descendant(
              of: find.byType(DocumentLogo),
              matching: find.byType(Image),
            );
            if (value == null) {
              expect(image, findsNothing);
            } else {
              final widget = tester.widget<Image>(image);
              expect((widget.image as NetworkImage).url, value);
              expect(widget.fit, BoxFit.contain);
            }
            expect(tester.takeException(), isNull);
          }
        },
      );
    }
  }
}
