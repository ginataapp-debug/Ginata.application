import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ginata_app/widgets/lagoon_overview.dart';

void main() {
  testWidgets(
    'Lagoon House uses current balances and routes guest, calendar and finance actions',
    (tester) async {
      final visits = <int>[];
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      tester.view.devicePixelRatio = 1;
      for (final w in [648, 320, 1280]) {
        tester.view.physicalSize = Size(w.toDouble(), 1800);
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: MediaQuery(
                data: MediaQueryData(
                  textScaler: TextScaler.linear(w == 320 ? 1.5 : 1),
                ),
                child: SingleChildScrollView(
                  child: LagoonOverview(
                    host: 'Amani',
                    today: DateTime(2026, 11, 11),
                    online: true,
                    gross: 148500,
                    collected: 124250,
                    pending: 24250,
                    profit: 90000,
                    period: 'Last 30 days',
                    loading: false,
                    onNavigate: visits.add,
                    stays: const [
                      {
                        'primary_guest': {'first_name': 'Test'},
                        'check_in_date': '2026-11-11',
                        'check_out_date': '2026-11-12',
                      },
                      {'check_out_date': '2026-11-11'},
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
        expect(tester.takeException(), isNull);
        expect(find.text('84% collected'), findsOneWidget);
        expect(find.text('Arriving'), findsOneWidget);
        expect(find.text('Departing'), findsOneWidget);
        if (w == 648) {
          expect(
            tester.getTopLeft(find.text('148,500')).dy,
            tester.getTopLeft(find.text('24,250')).dy,
          );
          await tester.tap(find.text('Test'));
          await tester.tap(find.text('Open Calendar →'));
          await tester.tap(find.text('24,250'));
          expect(visits, [3, 2, 4]);
        }
      }
    },
  );
}
