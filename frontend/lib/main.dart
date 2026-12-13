import 'dart:async';
import 'package:app_links/app_links.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import 'theme/ginata_theme.dart';
import 'theme/theme_controller.dart';
import 'services/auth_service.dart';
import 'services/oauth_callback_url.dart'
    if (dart.library.js_interop) 'services/oauth_callback_url_web.dart';
import 'services/api_service.dart';
import 'services/notification_center.dart';
import 'widgets/ginata_nav_shell.dart';
import 'screens/staff_management_screen.dart';
import 'screens/admin_dashboard_screen.dart';
import 'screens/admin_login_screen.dart';
import 'screens/login_screen.dart';
import 'screens/settings_screen.dart';
import 'screens/organization_settings_screen.dart';
import 'screens/reports_screen.dart';
import 'screens/team_workspace_screen.dart';
import 'screens/subscription_screen.dart';
import 'screens/server_unavailable_screen.dart';
import 'screens/home_dashboard_screen.dart';
import 'screens/unified_calendar_screen.dart';
import 'screens/reservations_screen.dart';
import 'screens/guest_forms_screen.dart';
import 'screens/invoice_studio_screen.dart';
import 'screens/template_settings_screen.dart';
import 'screens/manual_booking_dialog.dart';
import 'screens/properties_screen.dart';
import 'screens/finances_screen.dart';
import 'screens/messages_screen.dart';
import 'screens/tracker_screen.dart';
import 'screens/workspace_tour.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await ThemeController.instance.load();
  runApp(const GinataApp());
}

class GinataApp extends StatelessWidget {
  const GinataApp({super.key});

  static bool _isAdminPath(String value) {
    final path = value.split('?').first.replaceFirst(RegExp(r'^#'), '');
    return path == '/admin' ||
        path.startsWith('/admin/') ||
        path.replaceFirst(RegExp(r'/+$'), '').endsWith('/admin');
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: ThemeController.instance,
      builder: (context, _) => MaterialApp(
        title: 'Ginata',
        debugShowCheckedModeBanner: false,
        theme: buildGinataTheme(ThemeController.instance.appearance),
        routes: {
          '/': (_) => const AppEntryPoint(),
          '/admin': (_) => const AppEntryPoint(adminRoute: true),
        },
        onGenerateInitialRoutes: (route) {
          final location = Uri.base;
          final adminRoute =
              location.queryParameters['console'] == 'admin' ||
              _isAdminPath(route) ||
              _isAdminPath(location.path) ||
              _isAdminPath(location.fragment);
          return [
            MaterialPageRoute<void>(
              settings: RouteSettings(name: adminRoute ? '/admin' : '/'),
              builder: (_) => AppEntryPoint(adminRoute: adminRoute),
            ),
          ];
        },
      ),
    );
  }
}

/// Lightweight pre-auth loader shown only while the session is being checked.
class _LaunchLoader extends StatelessWidget {
  const _LaunchLoader();

  @override
  Widget build(BuildContext context) {
    return const Scaffold(body: Center(child: CircularProgressIndicator()));
  }
}

/// Determines the launch flow: auth check (loader) then login → main app.
class AppEntryPoint extends StatefulWidget {
  const AppEntryPoint({super.key, this.adminRoute = false});

  final bool adminRoute;

  @override
  State<AppEntryPoint> createState() => _AppEntryPointState();
}

class _AppEntryPointState extends State<AppEntryPoint> {
  bool? _adminVerified;
  bool _isStaff = false;
  bool _adminAfterGoogle = false;
  String? _adminError;

  bool get _wantsAdmin => widget.adminRoute || _adminAfterGoogle;
  SessionValidation? _sessionValidation;
  String? _googleAuthMessage;
  StreamSubscription<Uri>? _deepLinkSubscription;
  Uri? _lastGoogleCallback;

  @override
  void initState() {
    super.initState();
    ApiService.onUnauthorized = _handleUnauthorized;
    _initializeAuth();
  }

  Future<void> _handleUnauthorized() async {
    await AuthService.logout();
    if (mounted) {
      setState(() => _sessionValidation = SessionValidation.invalid);
    }
  }

  Future<void> _initializeAuth() async {
    try {
      await ApiService.init();
    } catch (error, stackTrace) {
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: error,
          stack: stackTrace,
          library: 'Ginata startup',
        ),
      );
      if (mounted) {
        setState(() => _sessionValidation = SessionValidation.unavailable);
      }
      return;
    }

    if (kIsWeb) {
      await _handleGoogleCallback(Uri.base);
    } else {
      final links = AppLinks();
      try {
        final initialUri = await links.getInitialLink();
        if (initialUri != null) await _handleGoogleCallback(initialUri);
      } on UnimplementedError {
        // Platforms without an App Links implementation still use normal auth.
      } on MissingPluginException {
        // Platforms without an App Links implementation still use normal auth.
      } on PlatformException catch (error) {
        if (mounted) {
          setState(() {
            _googleAuthMessage =
                'Could not read the Google sign-in callback. Please try again.';
          });
        }
        FlutterError.reportError(
          FlutterErrorDetails(
            exception: error,
            library: 'Ginata Google sign-in',
          ),
        );
      }
      try {
        _deepLinkSubscription = links.uriLinkStream.listen(
          (uri) => unawaited(_handleGoogleCallback(uri)),
          onError: (Object error) {
            if (error is MissingPluginException ||
                error is PlatformException ||
                error is UnimplementedError) {
              return;
            }
            FlutterError.reportError(
              FlutterErrorDetails(
                exception: error,
                library: 'Ginata Google sign-in deep links',
              ),
            );
          },
        );
      } on UnimplementedError {
        // Platforms without an App Links stream still use normal auth.
      } on MissingPluginException {
        // Platforms without an App Links stream still use normal auth.
      }
    }
    await _checkAuth();
  }

  Future<void> _checkAuth() async {
    final loggedIn = await AuthService.isLoggedIn();
    final validation = loggedIn
        ? await AuthService.validateSession()
        : SessionValidation.invalid;
    final isStaff =
        validation == SessionValidation.valid && await AuthService.isStaff();
    bool? adminVerified;
    if (_wantsAdmin && validation == SessionValidation.valid) {
      adminVerified = await _verifyAdminSession();
    }
    if (mounted) {
      setState(() {
        _sessionValidation = validation;
        _adminVerified = adminVerified;
        _isStaff = isStaff;
      });
    }
  }

  Future<bool> _verifyAdminSession() async {
    try {
      final session = await ApiService.fetchAdminSession();
      if (session['is_super_admin'] == true) {
        _adminError = null;
        return true;
      }
      _adminError =
          'This Google or Ginata account does not have Super Admin access.';
    } on ApiException catch (error) {
      _adminError = error.statusCode == 401
          ? 'Your session expired. Sign in again.'
          : error.statusCode == 403
          ? 'This Google or Ginata account does not have Super Admin access.'
          : 'Ginata could not verify admin access. Please try again.';
    } catch (_) {
      _adminError = 'Ginata could not verify admin access. Please try again.';
    }
    return false;
  }

  Future<String?> _startAdminGoogleSignIn() async {
    final result = await AuthService.beginGoogleSignIn(
      redirectUri: kIsWeb
          ? AuthService.googleWebRedirectUri(Uri.base)
          : AuthService.androidGoogleRedirectUri,
      adminConsole: true,
    );
    if (result['success'] != true) {
      return result['message']?.toString() ?? 'Could not start Google sign-in.';
    }
    final opened = await launchUrl(
      Uri.parse(result['url']!.toString()),
      mode: LaunchMode.externalApplication,
      webOnlyWindowName: '_self',
    );
    if (opened) return null;
    await AuthService.cancelGoogleSignIn();
    return 'Could not open Google sign-in. Please try again.';
  }

  Future<void> _handleGoogleCallback(Uri uri) async {
    if (!uri.queryParameters.containsKey('code') &&
        !uri.queryParameters.containsKey('error')) {
      return;
    }
    if (_lastGoogleCallback == uri) return;
    _lastGoogleCallback = uri;
    try {
      _adminAfterGoogle =
          await AuthService.isAdminGoogleCallback(uri) || _adminAfterGoogle;
      final result = await AuthService.handleGoogleCallback(uri);
      if (result == null || !mounted) return;
      if (result['success'] != true) {
        setState(() {
          _googleAuthMessage =
              result['message']?.toString() ??
              'Google sign-in failed. Please try again.';
        });
      }
      await _checkAuth();
    } catch (_) {
      if (mounted) {
        setState(() {
          _googleAuthMessage =
              'Could not restore Google sign-in in this browser. Please allow site storage and try again.';
          _sessionValidation = SessionValidation.invalid;
        });
      }
    } finally {
      if (kIsWeb) {
        final query = Map<String, String>.from(uri.queryParameters)
          ..remove('code')
          ..remove('error')
          ..remove('error_code')
          ..remove('error_description')
          ..remove('state');
        if (_wantsAdmin) query['console'] = 'admin';
        clearOAuthCallbackUrl(
          Uri(path: uri.path, queryParameters: query.isEmpty ? null : query),
        );
      }
    }
  }

  @override
  void dispose() {
    if (ApiService.onUnauthorized == _handleUnauthorized) {
      ApiService.onUnauthorized = null;
    }
    _deepLinkSubscription?.cancel();
    super.dispose();
  }

  Future<void> _onLoginSuccess() async {
    if (kIsWeb && Uri.base.queryParameters.containsKey('invite')) {
      clearOAuthCallbackUrl(Uri(path: Uri.base.path));
    }
    if (mounted) {
      setState(() {
        _sessionValidation = null;
      });
    }
    await _checkAuth();
  }

  Future<void> _signOut() async {
    await AuthService.logout();
    if (mounted) setState(() => _sessionValidation = SessionValidation.invalid);
  }

  @override
  Widget build(BuildContext context) {
    if (_sessionValidation == null) {
      return const _LaunchLoader();
    }

    final query = Uri.base.queryParameters;
    final wantsSignUp =
        query['mode'] == 'signup' || (query['invite'] ?? '').trim().isNotEmpty;

    if (_wantsAdmin) {
      if (_sessionValidation == SessionValidation.valid &&
          _adminVerified == true) {
        return AdminDashboardScreen(onLogout: _signOut);
      }
      return AdminLoginScreen(
        onLoginSuccess: _onLoginSuccess,
        onGoogleSignIn: _startAdminGoogleSignIn,
        loginMessage:
            _googleAuthMessage ??
            _adminError ??
            (_sessionValidation == SessionValidation.unavailable
                ? 'Ginata could not check your session. Please try again.'
                : null),
        onBackToHost: () {
          if (kIsWeb) clearOAuthCallbackUrl(Uri(path: Uri.base.path));
          Navigator.of(context).pushReplacementNamed('/');
        },
      );
    }

    return switch (_sessionValidation!) {
      SessionValidation.valid =>
        _isStaff
            ? TeamWorkspaceScreen(onSignOut: _signOut)
            : const MainNavigationShell(),
      SessionValidation.invalid => LoginScreen(
        onLoginSuccess: _onLoginSuccess,
        googleAuthMessage: _googleAuthMessage,
        initialMode: wantsSignUp ? 1 : 0,
      ),
      SessionValidation.unavailable => ServerUnavailableScreen(
        onRetry: _checkAuth,
        onSignOut: _signOut,
      ),
    };
  }
}

class MainNavigationShell extends StatefulWidget {
  const MainNavigationShell({super.key});

  @override
  State<MainNavigationShell> createState() => _MainNavigationShellState();
}

class _MainNavigationShellState extends State<MainNavigationShell> with WidgetsBindingObserver {
  int _currentIndex = 0;
  final _visitedTabs = <int>{0};
  final _refreshVersions = List<int>.filled(10, 0);
  bool _isSuperAdmin = false;
  StreamSubscription<HostNotification>? _notificationSub;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) => _showNewUserTour());
    _loadSuperAdmin();
    final center = NotificationCenter.instance;
    _notificationSub = center.incoming.listen(_onIncomingNotification);
    center.addListener(_onCenterChanged);
    center.start();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _notificationSub?.cancel();
    NotificationCenter.instance.removeListener(_onCenterChanged);
    NotificationCenter.instance.stop();
    super.dispose();
  }

  Future<void> _showNewUserTour() async {
    final profile = AuthService.tourProfile;
    final createdAt = profile?.createdAt;
    if (profile == null || profile.id.isEmpty || createdAt == null ||
        DateTime.now().toUtc().difference(createdAt.toUtc()) > const Duration(days: 1)) return;
    final prefs = await SharedPreferences.getInstance();
    final key = 'workspace_tour_seen_${profile.id}';
    if (!mounted || prefs.getBool(key) == true) return;
    await showWorkspaceTour(context, staff: profile.role != 'owner');
    await prefs.setBool(key, true);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted) {
      setState(() => _refreshVersions[_currentIndex]++);
    }
  }

  Future<void> _loadSuperAdmin() async {
    final isSuperAdmin = await AuthService.isSuperAdmin();
    if (mounted) setState(() => _isSuperAdmin = isSuperAdmin);
  }

  Future<void> _openAdminConsole() async {
    try {
      final session = await ApiService.fetchAdminSession();
      if (session['is_super_admin'] != true) return;
      if (!mounted) return;
      await Navigator.of(context).push<void>(
        MaterialPageRoute(builder: (_) => const AdminDashboardScreen()),
      );
    } on ApiException catch (error) {
      if (!mounted) return;
      if (error.statusCode == 401 || error.statusCode == 403) {
        setState(() => _isSuperAdmin = false);
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error.message)),
      );
    }
  }

  void _onCenterChanged() {
    if (mounted) setState(() {});
  }

  void _onIncomingNotification(HostNotification n) {
    if (!mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 8),
        backgroundColor: GinataColors.primary,
        content: Semantics(
          liveRegion: true,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                n.title,
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
              if (n.body.isNotEmpty)
                Text(
                  n.body,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 12),
                ),
            ],
          ),
        ),
        action: SnackBarAction(
          label: 'VIEW',
          textColor: GinataColors.brassGold,
          onPressed: () => _openNotification(n),
        ),
      ),
    );
  }

  void _openNotification(HostNotification n) {
    NotificationCenter.instance.markRead(n);
    final type = n.entityType;
    if (type == 'google_form_response' || type == 'guest_form_submission') {
      GuestFormsScreen.focusRequest.value = GuestRecordFocus(
        type!,
        n.entityId ?? '',
      );
      _onTabSelected(7);
    } else if (n.isGuestUpdate || type == 'guest_form') {
      _onTabSelected(7);
    }
  }

  void _showNotifications() {
    final center = NotificationCenter.instance;
    center.refresh();
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: GinataColors.surfaceOf(context),
      builder: (ctx) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.of(ctx).size.height * 0.8,
          ),
          child: ListenableBuilder(
            listenable: center,
            builder: (ctx, _) => Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 8, 8),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Notifications',
                          style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.bold,
                            color: GinataColors.primaryOf(context),
                          ),
                        ),
                      ),
                      if (center.unreadCount > 0)
                        TextButton(
                          onPressed: center.markAllRead,
                          child: const Text('Mark all read'),
                        ),
                    ],
                  ),
                ),
                if (center.recent.isEmpty)
                  Padding(
                    padding: EdgeInsets.fromLTRB(24, 16, 24, 32),
                    child: Text(
                      'No notifications yet. New guest check-ins will appear here.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: GinataColors.textSecondaryOf(context),
                      ),
                    ),
                  )
                else
                  Flexible(
                    child: ListView.separated(
                      shrinkWrap: true,
                      itemCount: center.recent.length,
                      separatorBuilder: (_, _) => const Divider(height: 1),
                      itemBuilder: (_, i) {
                        final n = center.recent[i];
                        return ListTile(
                          leading: Icon(
                            n.kind == 'google_reconnect'
                                ? Icons.link_off
                                : Icons.how_to_reg_outlined,
                            color: n.isRead
                                ? GinataColors.textMutedOf(context)
                                : GinataColors.primaryOf(context),
                          ),
                          title: Text(
                            n.title,
                            style: TextStyle(
                              fontWeight: n.isRead
                                  ? FontWeight.w500
                                  : FontWeight.bold,
                              fontSize: 14,
                            ),
                          ),
                          subtitle: Text(
                            '${n.body}${n.body.isEmpty ? '' : '\n'}${_relativeTime(n.createdAt)}',
                            maxLines: 3,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 12),
                          ),
                          isThreeLine: n.body.isNotEmpty,
                          trailing: n.isRead
                              ? null
                              : const Icon(
                                  Icons.circle,
                                  size: 10,
                                  color: GinataColors.brassGold,
                                  semanticLabel: 'Unread',
                                ),
                          onTap: () {
                            Navigator.pop(ctx);
                            _openNotification(n);
                          },
                        );
                      },
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  String _relativeTime(DateTime t) {
    final diff = DateTime.now().difference(t);
    if (diff.inMinutes < 1) return 'Just now';
    if (diff.inHours < 1) return '${diff.inMinutes} min ago';
    if (diff.inDays < 1) return '${diff.inHours} h ago';
    if (diff.inDays < 7) return '${diff.inDays} d ago';
    return '${t.day}/${t.month}/${t.year}';
  }

  void _onTabSelected(int index) {
    if (_currentIndex == index) return;
    setState(() {
      _currentIndex = index;
      _visitedTabs.add(index);
      _refreshVersions[index]++;
    });
  }

  void _openNewBookingModal() async {
    final created = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => const ManualBookingDialog(),
    );
    if (created == true && mounted) {
      setState(() => _refreshVersions[_currentIndex]++);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Reservation created and property calendar updated!'),
          backgroundColor: GinataColors.primary,
        ),
      );
    }
  }

  void _showMoreMenu() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: GinataColors.surfaceOf(context),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        child: Container(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.of(ctx).size.height * 0.85,
          ),
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 14),
                  decoration: BoxDecoration(
                    color: Colors.grey.shade300,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              Row(
                children: [
                  Image.asset(
                    'assets/images/brand_mark.png',
                    height: 22,
                    errorBuilder: (context, error, stackTrace) => Icon(
                      Icons.villa,
                      color: GinataColors.primaryOf(context),
                      size: 20,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    'Workspace tools',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.bold,
                      color: GinataColors.primaryOf(context),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  physics: const BouncingScrollPhysics(),
                  children: [
                    ListTile(
                      leading: Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: GinataColors.secondaryContainer,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Badge(
                          isLabelVisible:
                              NotificationCenter.instance.unreadCount > 0,
                          label: Text(
                            '${NotificationCenter.instance.unreadCount}',
                          ),
                          child: Icon(
                            Icons.notifications_outlined,
                            color: GinataColors.primaryOf(context),
                            size: 20,
                          ),
                        ),
                      ),
                      title: Text(
                        'Notifications',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 14,
                          color: GinataColors.textPrimaryOf(context),
                        ),
                      ),
                      subtitle: Text(
                        'New guest check-ins and sync alerts',
                        style: TextStyle(
                          fontSize: 11,
                          color: GinataColors.textSecondaryOf(context),
                        ),
                      ),
                      trailing: Icon(
                        Icons.chevron_right,
                        size: 20,
                        color: GinataColors.secondaryOf(context),
                      ),
                      onTap: () {
                        Navigator.pop(ctx);
                        _showNotifications();
                      },
                    ),
                    _moreSection('Hosting and guests'),
                    _moreMenuItem(Icons.palette_outlined, 'Host Profile & Brand Studio',
                      'Your details, logo and document designs', 6, ctx),
                    _moreMenuItem(
                      Icons.track_changes_outlined,
                      'Stay Tracker',
                      'Arrivals, departures, guests in-house & balances',
                      9,
                      ctx,
                    ),
                    _moreMenuItem(
                      Icons.account_balance_wallet_outlined,
                      'Finances & Expenses',
                      'Net profit, house expenses & cash collected',
                      4,
                      ctx,
                    ),
                    _moreMenuItem(
                      Icons.text_snippet_outlined,
                      'Messages',
                      'Guest templates, team tasks and replies',
                      5,
                      ctx,
                    ),
                    _moreMenuItem(
                      Icons.how_to_reg_outlined,
                      'Guest Check-ins',
                      'Share check-in links and review responses',
                      7,
                      ctx,
                    ),
                    _moreMenuItem(
                      Icons.receipt_long_outlined,
                      'Invoice Studio',
                      'Generate guest receipts, invoices & vouchers',
                      8,
                      ctx,
                    ),
                    _moreMenuItem(Icons.palette_outlined, 'Document Styles', 'Choose layouts and preview invoices and receipts', 6, ctx),
                    _moreSection('Settings and support'),
                    ListTile(
                      leading: const Icon(Icons.play_circle_outline),
                      title: const Text('Quick start guide'),
                      onTap: () {
                        Navigator.pop(ctx);
                        showWorkspaceTour(context, staff: (AuthService.tourProfile?.role ?? 'owner') != 'owner');
                      },
                    ),
                    _moreMenuRouteItem(
                      Icons.settings_outlined,
                      'Settings',
                      'Appearance, account, billing, team & support',
                      ctx,
                      SettingsScreen(onSignOut: _signOutToEntry),
                    ),
                    _moreMenuRouteItem(
                      Icons.workspace_premium_outlined,
                      'Subscription & Billing',
                      'Plans, trial status, M-Pesa payments & history',
                      ctx,
                      const SubscriptionScreen(),
                    ),
                    _moreMenuRouteItem(
                      Icons.insights_outlined,
                      'Financial Reports',
                      'Daily, monthly & annual reports with CSV/PDF export',
                      ctx,
                      const ReportsScreen(),
                    ),
                    _moreMenuRouteItem(
                      Icons.groups_2_outlined,
                      'Team & Permissions',
                      'Invite staff and control what they can access',
                      ctx,
                      const StaffManagementScreen(),
                    ),
                    _moreMenuRouteItem(
                      Icons.store_outlined,
                      'Organisation & Branding',
                      'Business details, logo, colours and account controls',
                      ctx,
                      const OrganizationSettingsScreen(),
                    ),
                    if (_isSuperAdmin)
                      _moreMenuRouteItem(
                        Icons.admin_panel_settings_outlined,
                        'Super Admin Console',
                        'Platform metrics, organisations, payments & plans',
                        ctx,
                        null,
                        onOpen: _openAdminConsole,
                        highlight: true,
                      ),
                    const SizedBox(height: 8),
                    ListTile(
                      leading: Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: GinataColors.errorContainer,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: const Icon(
                          Icons.logout,
                          color: GinataColors.alertTerracotta,
                          size: 20,
                        ),
                      ),
                      title: const Text(
                        'Sign Out',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 14,
                          color: GinataColors.alertTerracotta,
                        ),
                      ),
                      subtitle: Text(
                        'End your session',
                        style: TextStyle(
                          fontSize: 11,
                          color: GinataColors.textSecondaryOf(context),
                        ),
                      ),
                      onTap: () async {
                        Navigator.pop(ctx);
                        await _signOutToEntry();
                      },
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _moreSection(String title) => Padding(
    padding: const EdgeInsets.fromLTRB(14, 14, 0, 8),
    child: Text(title, style: Theme.of(context).textTheme.titleSmall),
  );

  Future<void> _signOutToEntry() async {
    await AuthService.logout();
    if (!mounted) return;
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const AppEntryPoint()),
      (route) => false,
    );
  }

  Widget _moreMenuItem(
    IconData icon,
    String title,
    String subtitle,
    int tabIndex,
    BuildContext ctx,
  ) {
    final isSelected = _currentIndex == tabIndex;
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: isSelected
            ? GinataColors.primaryContainerOf(context).withValues(alpha: 0.28)
            : GinataColors.surfaceSubduedOf(context),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isSelected
              ? GinataColors.primaryOf(context)
              : Colors.transparent,
          width: 1.2,
        ),
      ),
      child: ListTile(
        leading: Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: isSelected
                ? GinataColors.primaryOf(context)
                : GinataColors.surfaceOf(context),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(
            icon,
            color: isSelected
                ? GinataColors.onPrimaryOf(context)
                : GinataColors.primaryOf(context),
            size: 20,
          ),
        ),
        title: Text(
          title,
          style: TextStyle(
            fontWeight: FontWeight.bold,
            fontSize: 14,
            color: isSelected
                ? GinataColors.primaryOf(context)
                : GinataColors.textPrimaryOf(context),
          ),
        ),
        subtitle: Text(
          subtitle,
          style: TextStyle(
            fontSize: 11,
            color: GinataColors.textSecondaryOf(context),
          ),
        ),
        trailing: Icon(
          Icons.chevron_right,
          size: 20,
          color: GinataColors.secondaryOf(context),
        ),
        onTap: () {
          Navigator.pop(ctx);
          _onTabSelected(tabIndex);
        },
      ),
    );
  }

  Widget _moreMenuRouteItem(
    IconData icon,
    String title,
    String subtitle,
    BuildContext ctx,
    Widget? screen, {
    VoidCallback? onOpen,
    bool highlight = false,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: highlight
            ? GinataColors.brassGold.withValues(alpha: 0.12)
            : GinataColors.surfaceSubduedOf(context),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: highlight
              ? GinataColors.brassGold.withValues(alpha: 0.55)
              : Colors.transparent,
          width: 1.2,
        ),
      ),
      child: ListTile(
        leading: Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: highlight
                ? GinataColors.brassGold
                : GinataColors.surfaceOf(context),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(
            icon,
            color: highlight ? Colors.white : GinataColors.primaryOf(context),
            size: 20,
          ),
        ),
        title: Text(
          title,
          style: TextStyle(
            fontWeight: FontWeight.bold,
            fontSize: 14,
            color: GinataColors.textPrimaryOf(context),
          ),
        ),
        subtitle: Text(
          subtitle,
          style: TextStyle(
            fontSize: 11,
            color: GinataColors.textSecondaryOf(context),
          ),
        ),
        trailing: Icon(
          Icons.arrow_forward_ios,
          size: 14,
          color: GinataColors.secondaryOf(context),
        ),
        onTap: () {
          Navigator.pop(ctx);
          if (onOpen != null) {
            onOpen();
          } else if (screen != null) {
            Navigator.of(context).push(MaterialPageRoute(builder: (_) => screen));
          }
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final screens = [
      HomeDashboardScreen(
        onNavigateTab: _onTabSelected,
        onShowNotifications: _showNotifications,
        refreshVersion: _refreshVersions[0],
      ),
      PropertiesScreen(onNewBooking: _openNewBookingModal, refreshVersion: _refreshVersions[1]),
      UnifiedCalendarScreen(onNewBooking: _openNewBookingModal, refreshVersion: _refreshVersions[2]),
      ReservationsScreen(onOpenNewBooking: _openNewBookingModal, refreshVersion: _refreshVersions[3]),
      FinancesScreen(refreshVersion: _refreshVersions[4]),
      const MessagesScreen(),
      const TemplateSettingsScreen(),
      const GuestFormsScreen(),
      const InvoiceStudioScreen(),
      TrackerScreen(onOpenStays: () => _onTabSelected(3), refreshVersion: _refreshVersions[9]),
    ];

    const routesByIndex = [
      '/',
      '/properties',
      '/calendar',
      '/reservations',
      '/finances',
      '/messages',
      '/templates',
      '/guest-forms',
      '/invoices',
      '/tracker',
    ];

    return Scaffold(
      body: GinataNavShell(
        key: ValueKey('nav_shell'),
        currentRoute: routesByIndex[_currentIndex],
        onMoreSelected: _showMoreMenu,
        onAdminSelected: _isSuperAdmin ? _openAdminConsole : null,
        onSettingsSelected: () => Navigator.of(context).push<void>(
          MaterialPageRoute(
            builder: (_) => SettingsScreen(onSignOut: _signOutToEntry),
          ),
        ),
        screens: {
          '/': HomeDashboardScreen(
            onNavigateTab: _onTabSelected,
            onShowNotifications: _showNotifications,
          ),
          '/properties': PropertiesScreen(onNewBooking: _openNewBookingModal),
          '/calendar': UnifiedCalendarScreen(
            onNewBooking: _openNewBookingModal,
          ),
          '/reservations': ReservationsScreen(
            onOpenNewBooking: _openNewBookingModal,
          ),
          '/finances': FinancesScreen(),
          '/messages': MessagesScreen(),
          '/templates': TemplateSettingsScreen(),
          '/guest-forms': GuestFormsScreen(),
          '/invoices': InvoiceStudioScreen(),
          '/tracker': TrackerScreen(onOpenStays: () => _onTabSelected(3)),
        },
        onRouteChange: (route) {
          final routeToIndex = {
            '/': 0,
            '/properties': 1,
            '/calendar': 2,
            '/reservations': 3,
            '/finances': 4,
            '/messages': 5,
            '/templates': 6,
            '/guest-forms': 7,
            '/invoices': 8,
            '/tracker': 9,
          };
          final newIndex = routeToIndex[route] ?? 0;
          _onTabSelected(newIndex);
        },
        child: IndexedStack(index: _currentIndex, children: [
          for (var index = 0; index < screens.length; index++)
            _visitedTabs.contains(index) ? screens[index] : const SizedBox.shrink(),
        ]),
      ),
    );
  }
}
