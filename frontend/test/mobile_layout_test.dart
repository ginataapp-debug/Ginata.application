import 'package:ginata_app/theme/theme_controller.dart';
import 'package:ginata_app/screens/property_workspace_screen.dart';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ginata_app/services/api_service.dart';
import 'package:ginata_app/theme/ginata_theme.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:ginata_app/screens/home_dashboard_screen.dart';
import 'package:ginata_app/screens/login_screen.dart';
import 'package:ginata_app/screens/properties_screen.dart';
import 'package:ginata_app/screens/property_wizard_screen.dart';
import 'package:ginata_app/screens/reservations_screen.dart';
import 'package:ginata_app/screens/unified_calendar_screen.dart';
import 'package:ginata_app/screens/finances_screen.dart';
import 'package:ginata_app/screens/invoice_studio_screen.dart';
import 'package:ginata_app/screens/template_settings_screen.dart';
import 'package:ginata_app/screens/settings_screen.dart';
import 'package:ginata_app/screens/guest_forms_screen.dart';
import 'package:ginata_app/screens/tracker_screen.dart';
import 'package:ginata_app/screens/messages_screen.dart';
import 'package:ginata_app/screens/organization_settings_screen.dart';
import 'package:ginata_app/screens/team_workspace_screen.dart';
import 'package:ginata_app/screens/staff_management_screen.dart';
import 'package:ginata_app/screens/subscription_screen.dart';
import 'package:ginata_app/screens/reports_screen.dart';
import 'package:ginata_app/screens/document_archive_screen.dart';
import 'package:ginata_app/screens/manual_booking_dialog.dart';

void main() {
  testWidgets('Theme names contrast with the active settings card', (t) async {
    SharedPreferences.setMockInitialValues({});
    const storage = MethodChannel('plugins.it_nomads.com/flutter_secure_storage');
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(storage, (_) async => null);
    t.view.physicalSize = const Size(360, 900);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    for (final active in GinataAppearance.values) {
      final theme = buildGinataTheme(active);
      await t.pumpWidget(MaterialApp(theme: theme, home: const SettingsScreen()));
      await t.pumpAndSettle();
      for (final option in GinataAppearance.values) {
        final text = t.widget<Text>(find.text(option.label));
        final ink = text.style!.color!;
        final panel = theme.cardTheme.color!;
        final levels = [ink.computeLuminance(), Color.alphaBlend(panel, theme.scaffoldBackgroundColor).computeLuminance()]..sort();
        expect((levels.last + .05) / (levels.first + .05), greaterThanOrEqualTo(4.5), reason: option.label);
      }
    }
  });

  for (final filled in [false, true]) {
    for (final page in <Widget>[
      HomeDashboardScreen(onNavigateTab: (_) {}),
      LoginScreen(onLoginSuccess: () {}),
      PropertiesScreen(),
      PropertyWizardScreen(),
      const PropertyWorkspaceScreen(
        property: {
          'id': 'test',
          'name': 'Tamarind House',
          'nightly_rate': 15500,
        },
      ),
      ReservationsScreen(onOpenNewBooking: () {}),
      UnifiedCalendarScreen(onNewBooking: () {}),
      FinancesScreen(),
      InvoiceStudioScreen(),
      TemplateSettingsScreen(),
      SettingsScreen(),
      GuestFormsScreen(),
      TrackerScreen(onOpenStays: () {}),
      MessagesScreen(),
      OrganizationSettingsScreen(),
      TeamWorkspaceScreen(),
      StaffManagementScreen(),
      SubscriptionScreen(),
      ReportsScreen(),
      DocumentArchiveScreen(),
      ManualBookingDialog(),
    ]) {
      testWidgets('mobile layout ${page.runtimeType} populated=$filled', (
        t,
      ) async {
        SharedPreferences.setMockInitialValues({});
        const storage = MethodChannel(
          'plugins.it_nomads.com/flutter_secure_storage',
        );
        t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          storage,
          (call) async => null,
        );
        final original = ApiService.client;
        addTearDown(() {
          ApiService.client.close();
          ApiService.client = original;
          t.view.reset();
        });
        ApiService.client = MockClient((r) async {
          final today = DateTime.now();
          final value = switch (r.url.pathSegments.last) {
            'properties' => [
              {
                'id': 'p',
                'name': 'Café Naivasha Garden Retreat',
                'status': 'active',
                'units': [],
                'max_guests': 4,
                'default_nightly_rate': 12500,
              },
            ],
            'reservations' when filled => [
              {
                'id': 'r',
                'property_id': 'p',
                'primary_guest': {
                  'first_name': 'Élodie',
                  'last_name': 'Alexandria',
                },
                'property': {'id': 'p', 'name': 'Café Naivasha Garden Retreat'},
                'check_in_date': today.toIso8601String().split('T').first,
                'check_out_date': today
                    .add(const Duration(days: 3))
                    .toIso8601String()
                    .split('T')
                    .first,
                'reservation_status': 'confirmed',
                'number_of_nights': 3,
                'total_amount': 1200000,
                'amount_paid': 200000,
                'balance_due': 1000000,
                'payment_status': 'partial',
                'booking_source': 'booking_com',
                'number_of_guests': 4,
                'currency': 'KES',
              },
            ],
            'summary' => {
              'gross_revenue': 9200000,
              'pending_balance': 1000000,
              'net_operating_profit': 7890000,
              'collected_revenue': 8200000,
            },
            'organization' ||
            'branding' ||
            'me' ||
            'reports' ||
            'today' ||
            'preferences' ||
            'settings' => {},
            'subscription' when !filled => {
              'plan': 'trial',
              'status': 'trialing',
              'trial_ends_at': today
                  .add(const Duration(days: 4))
                  .toIso8601String(),
            },
            'subscription' => {'plan': 'premium', 'status': 'active'},
            _ => [],
          };
          return http.Response.bytes(utf8.encode(jsonEncode(value)), 200);
        });
        t.view.devicePixelRatio = 1;
        for (final (size, scale) in [
          (const Size(320, 640), 1.3),
          (const Size(390, 844), 1.0),
          (const Size(740, 360), 1.0),
          (const Size(844, 390), 1.15),
        ]) {
          t.view.physicalSize = size;
          await t.pumpWidget(
            MaterialApp(
              theme: buildGinataTheme(),
              home: Builder(
                builder: (context) => MediaQuery(
                  data: MediaQuery.of(context).copyWith(
                    textScaler: TextScaler.linear(scale),
                    padding: const EdgeInsets.only(bottom: 20),
                  ),
                  child: page,
                ),
              ),
            ),
          );
          await t.pump();
          await t.pump(const Duration(milliseconds: 700));

          if (page is ReservationsScreen && size.width == 320) {
            t.view.viewInsets = const FakeViewPadding(bottom: 290);
            await t.pump();
            t.view.resetViewInsets();
          }
          await t.pumpWidget(const SizedBox.shrink());
          await t.pump();
          await t.pump(const Duration(milliseconds: 700));
        }
      });
    }
  }
}
