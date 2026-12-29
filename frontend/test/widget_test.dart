import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ginata_app/main.dart';
import 'package:ginata_app/screens/login_screen.dart';
import 'package:ginata_app/screens/splash_screen.dart';
import 'package:ginata_app/screens/payment_modal.dart';
import 'package:ginata_app/theme/ginata_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('password login stays available without a Google provider', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: LoginScreen(onLoginSuccess: () {}, googleAvailable: false),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Continue with Google'), findsNothing);
    expect(find.text('or continue with email'), findsNothing);
    expect(find.text('Sign In to Host Portal'), findsOneWidget);
    expect(find.text('Forgot password?'), findsOneWidget);
  });

  test('light Ginata theme uses legible action colors', () {
    final theme = buildGinataTheme();
    final button = theme.elevatedButtonTheme.style!;
    double contrast(Color first, Color second) {
      final firstLuminance = first.computeLuminance();
      final secondLuminance = second.computeLuminance();
      final lighter = firstLuminance > secondLuminance
          ? firstLuminance
          : secondLuminance;
      final darker = firstLuminance > secondLuminance
          ? secondLuminance
          : firstLuminance;
      return (lighter + 0.05) / (darker + 0.05);
    }

    expect(theme.colorScheme.brightness, Brightness.light);
    expect(button.backgroundColor!.resolve({}), theme.colorScheme.primary);
    expect(button.foregroundColor!.resolve({}), theme.colorScheme.onPrimary);
    expect(
      contrast(theme.colorScheme.onPrimary, theme.colorScheme.primary),
      greaterThanOrEqualTo(4.5),
    );
  });

  testWidgets('host login fits phone viewports in light theme', (tester) async {
    tester.view.physicalSize = const Size(360, 740);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        theme: buildGinataTheme(),
        home: LoginScreen(onLoginSuccess: () {}),
      ),
    );
    await tester.pumpAndSettle();

    final scaffoldContext = tester.element(find.byType(Scaffold).first);
    expect(Theme.of(scaffoldContext).brightness, Brightness.light);
    expect(find.text('Sign In to Host Portal'), findsOneWidget);
    expect(find.text('Forgot password?'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'restored original splash displays Ginata logo and completes cleanly',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      var completed = false;
      await tester.pumpWidget(
        MaterialApp(home: SplashScreen(onComplete: () => completed = true)),
      );

      expect(find.text('Ginata'), findsOneWidget);
      expect(find.text('Property Management'), findsOneWidget);
      expect(
        find.byWidgetPredicate(
          (widget) =>
              widget is Image &&
              widget.image is AssetImage &&
              (widget.image as AssetImage).assetName ==
                  'assets/images/logo.png',
        ),
        findsOneWidget,
      );

      await tester.pump(const Duration(milliseconds: 1200));
      await tester.pumpAndSettle();
      expect(completed, isTrue);
    },
  );

  testWidgets('host sign-in screen is usable on a phone viewport', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 740);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(home: LoginScreen(onLoginSuccess: () {})),
    );
    await tester.pumpAndSettle();

    expect(find.text('Sign In to Host Portal'), findsOneWidget);
    expect(find.text('Create Account'), findsOneWidget);
    expect(find.text('Continue with Google'), findsOneWidget);
    expect(find.byType(TextFormField), findsNWidgets(2));
    final passwordField = tester.getCenter(
      find.widgetWithText(TextFormField, 'Password *'),
    );
    final forgotPasswordLink = tester.getCenter(find.text('Forgot password?'));
    expect(forgotPasswordLink.dy, greaterThan(passwordField.dy));
    expect(tester.state<FormState>(find.byType(Form)).validate(), isFalse);
    await tester.pumpAndSettle();
    expect(find.text('Please enter your email'), findsOneWidget);
    await tester.tap(find.text('Create Account'));
    await tester.pumpAndSettle();
    expect(find.text('Continue with Google'), findsOneWidget);
    expect(find.byType(TextFormField), findsNWidgets(5));
    expect(find.text('Please enter your email'), findsNothing);
    expect(find.text('Please enter your password'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('host sign-in screen adapts to a wide desktop viewport', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1440, 960);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(home: LoginScreen(onLoginSuccess: () {})),
    );
    await tester.pumpAndSettle();

    expect(find.text('Your short stays,\nat a glance.'), findsOneWidget);
    expect(find.text('Continue with Google'), findsOneWidget);
    expect(find.text('Sign In to Host Portal'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  for (final size in const [
    Size(320, 568),
    Size(375, 812),
    Size(768, 1024),
    Size(900, 700),
    Size(1099, 800),
    Size(1100, 600),
    Size(1440, 900),
    Size(1440, 480),
  ]) {
    testWidgets('login and signup fit ${size.width} x ${size.height}', (
      tester,
    ) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MaterialApp(
          theme: buildGinataTheme(),
          home: LoginScreen(onLoginSuccess: () {}),
        ),
      );
      await tester.pumpAndSettle();

      final split = size.width >= 1100 && size.height >= 600;
      expect(
        find.byKey(const ValueKey('login-story-scroll')),
        split ? findsOneWidget : findsNothing,
      );
      final google = find.widgetWithText(
        OutlinedButton,
        'Continue with Google',
      );
      expect(tester.widget<OutlinedButton>(google).onPressed, isNotNull);
      expect(tester.getSize(google).height, greaterThanOrEqualTo(52));
      final signup = find.widgetWithText(TextButton, 'Create Account');
      expect(tester.getSize(signup).height, greaterThanOrEqualTo(48));
      final email = find.widgetWithText(TextFormField, 'Host Email Address *');
      final bounds = tester.getRect(email);
      expect(bounds.left, greaterThanOrEqualTo(0));
      expect(bounds.right, lessThanOrEqualTo(size.width));
      // At the old 900px breakpoint, the double form padding made this tiny.
      if (size.width >= 768) expect(bounds.width, greaterThanOrEqualTo(360));
      expect(tester.takeException(), isNull);

      final signIn = find.widgetWithText(
        ElevatedButton,
        'Sign In to Host Portal',
      );
      await tester.ensureVisible(signIn);
      await tester.pumpAndSettle();
      expect(signIn.hitTestable(), findsOneWidget);
      await tester.tap(signIn);
      await tester.pumpAndSettle();
      expect(find.text('Please enter your email'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.ensureVisible(signup);
      await tester.pumpAndSettle();
      await tester.tap(signup);
      await tester.pumpAndSettle();
      expect(find.byType(TextFormField), findsNWidgets(5));
      final create = find.widgetWithText(ElevatedButton, 'Create Host Account');
      await tester.ensureVisible(create);
      await tester.pumpAndSettle();
      expect(create.hitTestable(), findsOneWidget);
      await tester.tap(create);
      await tester.pumpAndSettle();
      expect(find.text('Please confirm your password'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('large text and keyboard keep login and recovery reachable', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetViewInsets);
    await tester.pumpWidget(
      MaterialApp(
        theme: buildGinataTheme(),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(1.6)),
          child: child!,
        ),
        home: LoginScreen(onLoginSuccess: () {}),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    final email = find.widgetWithText(TextFormField, 'Host Email Address *');
    await tester.ensureVisible(email);
    await tester.enterText(email, 'host@example.com');
    tester.view.viewInsets = const FakeViewPadding(bottom: 260);
    await tester.pumpAndSettle();
    final password = find.widgetWithText(TextFormField, 'Password *');
    await tester.ensureVisible(password);
    await tester.enterText(password, 'a-private-password');
    await tester.ensureVisible(find.byTooltip('Show password'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Show password'));
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<TextField>(
            find.descendant(of: password, matching: find.byType(TextField)),
          )
          .obscureText,
      isFalse,
    );
    expect(tester.takeException(), isNull);

    // Closing the keyboard and opening recovery must preserve the entered email.
    tester.view.resetViewInsets();
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
    final forgot = find.widgetWithText(TextButton, 'Forgot password?');
    await tester.ensureVisible(forgot);
    await tester.pumpAndSettle();
    expect(tester.getSize(forgot).height, greaterThanOrEqualTo(48));
    await tester.tap(forgot);
    await tester.pumpAndSettle();
    expect(find.text('Reset your password'), findsOneWidget);
    final resetEmail = find.widgetWithText(TextField, 'Account email');
    expect(
      tester.widget<TextField>(resetEmail).controller!.text,
      'host@example.com',
    );
    expect(tester.takeException(), isNull);
    await tester.tap(find.widgetWithText(TextButton, 'Cancel'));
    await tester.pumpAndSettle();

    final signup = find.widgetWithText(TextButton, 'Create Account');
    await tester.ensureVisible(signup);
    await tester.pumpAndSettle();
    await tester.tap(signup);
    await tester.pumpAndSettle();
    final create = find.widgetWithText(ElevatedButton, 'Create Host Account');
    await tester.ensureVisible(create);
    await tester.pumpAndSettle();
    expect(create.hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'reduced-motion login is visible without its entrance transition',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: const MediaQueryData(disableAnimations: true),
            child: LoginScreen(onLoginSuccess: () {}),
          ),
        ),
      );
      final login = find.byType(LoginScreen);
      final fade = tester.widget<FadeTransition>(
        find.descendant(of: login, matching: find.byType(FadeTransition)).first,
      );
      final slide = tester.widget<SlideTransition>(
        find
            .descendant(of: login, matching: find.byType(SlideTransition))
            .first,
      );
      expect(fade.opacity.value, 1);
      expect(slide.position.value, Offset.zero);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('app opens host login after any seasonal intro', (tester) async {
    SharedPreferences.setMockInitialValues({});
    const channel = MethodChannel(
      'plugins.it_nomads.com/flutter_secure_storage',
    );
    const appLinksChannel = MethodChannel('com.llfbandit.app_links/messages');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          if (call.method == 'read') return null;
          return null;
        });
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(appLinksChannel, (call) async => null);
    addTearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null);
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(appLinksChannel, null);
    });

    await tester.pumpWidget(const GinataApp());
    expect(find.byType(SplashScreen), findsNothing);
    await tester.pump(const Duration(milliseconds: 1200));
    if (find.text('Skip').evaluate().isNotEmpty) {
      await tester.tap(find.text('Skip'));
      await tester.pump();
    }
    await tester.pumpAndSettle();
    expect(find.text('Sign In to Host Portal'), findsOneWidget);
    expect(find.text('Skip'), findsNothing);
  });

  testWidgets('admin deep link can return to host sign-in', (tester) async {
    tester.platformDispatcher.defaultRouteNameTestValue = '/admin';
    addTearDown(tester.platformDispatcher.clearDefaultRouteNameTestValue);
    SharedPreferences.setMockInitialValues({});
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    const channels = [
      MethodChannel('plugins.it_nomads.com/flutter_secure_storage'),
      MethodChannel('com.llfbandit.app_links/messages'),
    ];
    for (final channel in channels) {
      messenger.setMockMethodCallHandler(channel, (_) async => null);
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    }

    await tester.pumpWidget(const GinataApp());
    await tester.pumpAndSettle();
    expect(find.text('Sign in to console'), findsOneWidget);
    final consoleButton = tester.element(find.text('Sign in to console'));
    expect(ModalRoute.of(consoleButton)?.settings.name, '/admin');

    expect(find.text('Continue with Google'), findsOneWidget);
    final back = find.text('Back to host sign in');
    await tester.ensureVisible(back);
    await tester.tap(back);
    await tester.pumpAndSettle();
    expect(find.text('Sign In to Host Portal'), findsOneWidget);
  });

  testWidgets('reduced-motion splash completes exactly once', (tester) async {
    var completed = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(disableAnimations: true),
          child: SplashScreen(onComplete: () => completed++),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 500));
    expect(completed, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('payment choices preserve cents and fit a phone', (tester) async {
    tester.view.physicalSize = const Size(360, 740);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: PaymentModal(
            reservationId: 'test-reservation',
            totalAmount: 1001.50,
            balanceDue: 1001.50,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final amount = tester.widget<TextFormField>(
      find.byType(TextFormField).first,
    );
    expect(amount.controller!.text, '1001.50');
    await tester.tap(find.text('Half'));
    await tester.pump();
    expect(amount.controller!.text, '500.75');
    await tester.tap(find.text('Pay in full'));
    await tester.pump();
    expect(amount.controller!.text, '1001.50');
    expect(tester.takeException(), isNull);
  });

  test('KES formatting remains consistent', () {
    final sample = GinataFormatters.formatKES(15000);
    expect(sample, contains('KES'));
    expect(sample, contains('15,000'));
    expect(GinataFormatters.formatKES(1001.50), 'KES 1,001.50');
    expect(GinataFormatters.formatKES(500.75), 'KES 500.75');
    for (final invalid in [
      double.nan,
      double.infinity,
      double.negativeInfinity,
      1e308,
    ]) {
      expect(GinataFormatters.formatKES(invalid), '—');
    }
  });
}
