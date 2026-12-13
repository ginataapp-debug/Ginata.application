import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ginata_app/screens/properties_screen.dart';
import 'package:ginata_app/services/api_service.dart';
import 'package:ginata_app/theme/ginata_theme.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  for (final width in [320, 390, 1280]) {
    for (final count in [null, 1, 2]) {
      testWidgets('property width $width count $count', (tester) async {
        tester.view.physicalSize = Size(width.toDouble(), 844);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final old = ApiService.client;
        ApiService.client = MockClient(
          (req) async => http.Response(
            jsonEncode(
              req.url.path.endsWith('/properties')
                  ? [
                      {
                        'id': 'a',
                        'name':
                            'Nairobi garden apartment overlooking the river',
                        'status': 'active',
                        'bedrooms': count,
                        'bathrooms': count,
                        'max_guests': count,
                        'default_nightly_rate': '15999.00',
                        'city': 'Nairobi',
                        'units': [],
                      },
                    ]
                  : [],
            ),
            200,
          ),
        );
        addTearDown(() {
          ApiService.client.close();
          ApiService.client = old;
        });
        await tester.pumpWidget(
          MaterialApp(
            theme: buildGinataTheme(),
            home: const PropertiesScreen(),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        String labels() => tester
            .widgetList<Text>(find.byType(Text))
            .map((t) => t.data ?? '')
            .join('|');
        await tester.drag(find.byType(ListView).first, const Offset(0, -440));
        await tester.pumpAndSettle();
        expect(labels(), contains('Nairobi garden'));
        if (count != null) {
          expect(
            labels(),
            contains(
              count == 1
                  ? '1 bedroom|1 bathroom|1 guest'
                  : '2 bedrooms|2 bathrooms|2 guests',
            ),
          );
        }
        expect(labels(), isNot(matches(RegExp(r'null |â|Ã|Â|�'))));
        await tester.drag(find.byType(ListView).first, const Offset(0, 500));
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('List view'));
        await tester.pumpAndSettle();
        await tester.drag(find.byType(ListView).first, const Offset(0, -400));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(labels(), isNot(matches(RegExp(r'null |â|Ã|Â|�'))));
      });
    }
  }
}
