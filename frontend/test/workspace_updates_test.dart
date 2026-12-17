import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:ginata_app/services/api_service.dart';
import 'package:ginata_app/screens/invoice_studio_screen.dart';
import 'package:ginata_app/services/notification_center.dart';
import 'package:ginata_app/services/workspace_updates.dart';
import 'package:ginata_app/theme/ginata_theme.dart';
import 'package:ginata_app/theme/theme_controller.dart';
import 'package:ginata_app/widgets/ginata_notice.dart';

class _ReadProbe extends StatefulWidget {
  const _ReadProbe(this.read);
  final Future<void> Function() read;

  @override
  State<_ReadProbe> createState() => _ProbeState();
}

class _ProbeState extends State<_ReadProbe>
    with VisibleWorkspaceRead<_ReadProbe> {
  @override
  Future<void> readVisibleData() => widget.read();

  @override
  Widget build(BuildContext context) => const SizedBox();
}

void main() {
  testWidgets(
    'invoice startup failure recovers without losing a successful view',
    (tester) async {
      final previous = ApiService.client;
      final old = ApiService.authToken;
      addTearDown(() {
        ApiService.client = previous;
        ApiService.authToken = old;
      });
      var fail = true;
      var invoiceReads = 0;
      final methods = <String>[];
      ApiService.authToken = 'test-session';
      ApiService.client = MockClient((req) async {
        methods.add(req.method);
        if (req.url.path.endsWith('/invoices')) {
          invoiceReads++;
          if (fail) return http.Response('{}', 503);
        }
        return http.Response(
          req.url.path.endsWith('/organization') ? '{}' : '[]',
          200,
        );
      });
      await tester.pumpWidget(
        MaterialApp(
          theme: buildGinataTheme(),
          home: const InvoiceStudioScreen(),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Try again'), findsOneWidget);
      fail = false;
      await tester.tap(find.text('Try again'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('New Document'), findsOneWidget);
      fail = true;
      WorkspaceUpdates.signal();
      await tester.pumpAndSettle();
      expect(invoiceReads, 3);
      expect(methods, everyElement('GET'));
      expect(find.byTooltip('New Document'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  test(
    'the two alternate appearances have distinct type, surfaces and geometry',
    () {
      final sage = buildGinataTheme(GinataAppearance.sage);
      final boutique = buildGinataTheme(GinataAppearance.boutique);
      expect(
        sage.appBarTheme.titleTextStyle!.fontFamily,
        isNot('Ginata Serif'),
      );
      expect(boutique.appBarTheme.titleTextStyle!.fontFamily, 'Ginata Serif');
      expect(sage.cardColor.a, lessThan(1));
      expect(boutique.cardColor.a, 1);
      expect(sage.cardTheme.shape, isNot(boutique.cardTheme.shape));
      for (final theme in [sage, boutique]) {
        final c = theme.colorScheme;
        expect((1.05) / (c.primary.computeLuminance() + .05), greaterThan(4.5));
        expect(
          (c.surface.computeLuminance() + .05) /
              (c.onSurface.computeLuminance() + .05),
          greaterThan(4.5),
        );
        expect(theme.snackBarTheme.behavior, SnackBarBehavior.floating);
      }
    },
  );

  testWidgets(
    'only visible reads run, no overlaps, background pauses, resume catches up',
    (tester) async {
      var reads = 0, hidden = 0;
      final block = Completer<void>();
      await tester.pumpWidget(
        MaterialApp(
          builder: (_, child) => WorkspaceUpdates(child: child!),
          home: Scaffold(
            body: Column(
              children: [
                _ReadProbe(() async {
                  reads++;
                  await block.future;
                }),
                TickerMode(
                  enabled: false,
                  child: _ReadProbe(() async {
                    hidden++;
                  }),
                ),
              ],
            ),
          ),
        ),
      );
      WorkspaceUpdates.signal();
      WorkspaceUpdates.signal();
      expect(reads, 1);
      expect(hidden, 0);
      block.complete();
      await tester.pump();
      await tester.pump(const Duration(seconds: 46));
      expect(reads, 2);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump(const Duration(minutes: 2));
      expect(reads, 2);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      expect(reads, 3);
      expect(hidden, 0);
      await tester.pumpWidget(const SizedBox());
      WorkspaceUpdates.signal();
      expect(reads, 3);
    },
  );

  testWidgets('an old inbox response is ignored after sign-out', (
    tester,
  ) async {
    final previous = ApiService.client;
    final old = ApiService.authToken;
    final inbox = NotificationCenter.instance;
    addTearDown(() {
      inbox.stop();
      ApiService.client = previous;
      ApiService.authToken = old;
    });
    ApiService.authToken = 'temporary-test-session';
    final response = Completer<http.Response>();
    var calls = 0;
    ApiService.client = MockClient((req) async {
      calls++;
      return response.future;
    });
    inbox.start();
    await tester.pump(const Duration(milliseconds: 1));
    expect(calls, 1);
    inbox.stop();
    ApiService.authToken = null;
    response.complete(
      http.Response(jsonEncode({'latest_id': 'stale', 'unread_count': 5}), 200),
    );
    await tester.pump();
    await tester.pump(const Duration(minutes: 1));
    expect(calls, 1);
    expect(inbox.unreadCount, 0);
    expect(inbox.recent, isEmpty);
  });

  testWidgets(
    'long floating alerts fit at narrow width and can be opened or dismissed',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(320, 640));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      var opened = 0, dismissed = 0;
      for (final appearance in GinataAppearance.values) {
        await tester.pumpWidget(
          MaterialApp(
            theme: buildGinataTheme(appearance),
            home: MediaQuery(
              data: const MediaQueryData(textScaler: TextScaler.linear(1.5)),
              child: Scaffold(
                body: GinataNotice(
                  notification: HostNotification(
                    id: 'notice',
                    kind: 'guest_check_in',
                    title: 'New check-in for Garden Villa',
                    body:
                        'Your guest has completed the arrival form. Check the guest list for details.',
                    entityType: 'guest_form',
                    entityId: null,
                    isRead: false,
                    createdAt: DateTime(2026),
                  ),
                  onOpen: () => opened++,
                  onDismiss: () => dismissed++,
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.binding.setSurfaceSize(const Size(740, 360));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(tester.getSize(find.byTooltip('Dismiss notification')).height, greaterThanOrEqualTo(48));
        await tester.binding.setSurfaceSize(const Size(320, 640));
        await tester.pumpAndSettle();
        await tester.tap(find.text('New check-in for Garden Villa'));
        await tester.tap(find.byTooltip('Dismiss notification'));
        expect(tester.takeException(), isNull);
      }
      expect(opened, GinataAppearance.values.length);
      expect(dismissed, GinataAppearance.values.length);
    },
  );
}
