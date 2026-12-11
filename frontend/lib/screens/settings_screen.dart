import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../services/api_service.dart';
import '../services/auth_service.dart';
import '../theme/ginata_theme.dart';
import '../theme/ginata_ui.dart';
import '../theme/theme_controller.dart';
import '../widgets/profile_avatar_button.dart';
import 'organization_settings_screen.dart';
import 'reports_screen.dart';
import 'staff_management_screen.dart';
import 'subscription_screen.dart';

/// Unified workspace settings: appearance, account, billing, team, branding,
/// support and session controls in one place.
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key, this.onSignOut, this.onOpenAdmin});

  final Future<void> Function()? onSignOut;
  final VoidCallback? onOpenAdmin;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  String _name = 'Host';
  String _email = '';
  String _phone = '';
  bool _loading = true;
  bool _connectingGoogle = false;
  Map<String, dynamic>? _profile;

  static const _websiteUrl = 'https://ginata-application.pages.dev/';
  static const _supportEmail = 'ginata.app@gmail.com';

  @override
  void initState() {
    super.initState();
    _loadProfile();
    _loadAccount();
    AuthService.googleLinkVersion.addListener(_loadAccount);
  }

  @override
  void dispose() {
    AuthService.googleLinkVersion.removeListener(_loadAccount);
    super.dispose();
  }

  Future<void> _loadAccount() async {
    try {
      final profile = await ApiService.fetchProfile();
      if (mounted) setState(() => _profile = profile);
    } catch (_) {
      // Keep the other settings available during an account-status error.
    }
  }

  Future<void> _connectGoogle() async {
    if (_connectingGoogle) return;
    setState(() => _connectingGoogle = true);
    try {
      final result = await AuthService.beginGoogleSignIn(
        redirectUri: kIsWeb
            ? AuthService.googleWebRedirectUri(Uri.base)
            : AuthService.androidGoogleRedirectUri,
        linkAccount: true,
      );
      if (!mounted) return;
      if (result['success'] != true) {
        throw StateError(
          result['message']?.toString() ??
              'Could not start Google account linking.',
        );
      }
      final launched = await launchUrl(
        Uri.parse(result['url'].toString()),
        mode: LaunchMode.externalApplication,
        webOnlyWindowName: '_self',
      );
      if (!launched) {
        await AuthService.cancelGoogleSignIn();
        throw StateError('Could not open Google account linking.');
      }
    } catch (error) {
      if (mounted) {
        final message = error is StateError
            ? error.message
            : 'Could not open Google account linking.';
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(message)));
      }
    } finally {
      if (mounted) setState(() => _connectingGoogle = false);
    }
  }

  Future<void> _loadProfile() async {
    final results = await Future.wait([
      AuthService.getHostName(),
      AuthService.getHostEmail(),
      AuthService.getHostPhone(),
    ]);
    if (!mounted) return;
    setState(() {
      _name = results[0].trim().isEmpty ? 'Host' : results[0].trim();
      _email = results[1].trim();
      _phone = results[2].trim();
      _loading = false;
    });
  }

  Future<void> _open(Uri uri) async {
    final opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!opened && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not open ${uri.toString()}')),
      );
    }
  }

  Future<void> _confirmSignOut() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Sign out of Ginata?'),
        content: const Text(
          'Your properties, bookings, documents and financial records stay safe. '
          'You can sign back in at any time.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: GinataColors.alertTerracotta,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Sign Out'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    if (widget.onSignOut != null) {
      await widget.onSignOut!();
      return;
    }
    await AuthService.logout();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final appearance = ThemeController.instance;

    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 40),
        children: [
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: theme.scaffoldBackgroundColor,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(
                color: GinataColors.primary.withValues(alpha: 0.1),
              ),
            ),
            child: Row(
              children: [
                ProfileAvatarButton(name: _name, size: 52),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _loading ? 'Loading profile...' : _name,
                        style: TextStyle(
                          color: GinataColors.textPrimary,
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      if (_email.isNotEmpty) ...[
                        const SizedBox(height: 3),
                        Text(
                          _email,
                          style: TextStyle(
                            color: GinataColors.textSecondary,
                            fontSize: 12,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                      if (_phone.isNotEmpty) ...[
                        const SizedBox(height: 2),
                        Text(
                          _phone,
                          style: TextStyle(
                            color: GinataColors.textMuted,
                            fontSize: 11.5,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Edit profile',
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => const OrganizationSettingsScreen(),
                    ),
                  ),
                  icon: Icon(Icons.edit_outlined, color: GinataColors.primary),
                ),
              ],
            ),
          ),
          const SizedBox(height: 22),
          _sectionLabel('APPEARANCE'),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: theme.cardColor,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: theme.dividerColor.withValues(alpha: 0.4),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Appearance',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 14,
                    color: theme.colorScheme.onSurface,
                  ),
                ),
                const SizedBox(height: 8),
                ListenableBuilder(
                  listenable: appearance,
                  builder: (context, _) => Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      for (final option in GinataAppearance.values)
                        ChoiceChip(
                          label: Text(option.label),
                          selected: appearance.appearance == option,
                          onSelected: (selected) async {
                            if (!selected) return;
                            final messenger = ScaffoldMessenger.of(context);
                            try {
                              await appearance.setAppearance(option);
                            } catch (_) {
                              if (messenger.mounted) {
                                messenger.showSnackBar(
                                  const SnackBar(
                                    content: Text(
                                      'The theme is active but could not be saved on this device.',
                                    ),
                                  ),
                                );
                              }
                            }
                          },
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 22),
          _sectionLabel('ACCOUNT ACCESS'),
          if (_profile?['google_linked'] == true)
            ListTile(
              leading: const Icon(Icons.check_circle_outline),
              title: const Text('Google account linked'),
              subtitle: Text((_profile?['google_email'] ?? _email).toString()),
            )
          else
            _actionTile(
              context,
              icon: Icons.link_outlined,
              title: _connectingGoogle
                  ? 'Connecting Google…'
                  : 'Link Google account',
              subtitle: 'Use Google to sign in to this Ginata account',
              onTap: _connectGoogle,
            ),
          const SizedBox(height: 22),
          _sectionLabel('WORKSPACE'),
          if (_profile?['is_super_admin'] == true && widget.onOpenAdmin != null)
            _actionTile(
              context,
              icon: Icons.admin_panel_settings_outlined,
              title: 'Super Admin console',
              subtitle: 'Manage the Ginata platform',
              onTap: widget.onOpenAdmin!,
            ),
          _settingsTile(
            context,
            icon: Icons.workspace_premium_outlined,
            title: 'Subscription & billing',
            subtitle: 'Plan, trial, M-Pesa payments and receipts',
            screen: const SubscriptionScreen(),
          ),
          _settingsTile(
            context,
            icon: Icons.groups_2_outlined,
            title: 'Team & permissions',
            subtitle: 'Invite staff and control workspace access',
            screen: const StaffManagementScreen(),
          ),
          _settingsTile(
            context,
            icon: Icons.store_outlined,
            title: 'Organisation & branding',
            subtitle: 'Business details, logo, colours and account controls',
            screen: const OrganizationSettingsScreen(),
          ),
          _settingsTile(
            context,
            icon: Icons.insights_outlined,
            title: 'Financial reports',
            subtitle: 'Daily, monthly and annual exports',
            screen: const ReportsScreen(),
          ),
          const SizedBox(height: 22),
          _sectionLabel('WEBSITE & SUPPORT'),
          _actionTile(
            context,
            icon: Icons.public,
            title: 'Visit ginata website',
            subtitle: 'Plans, free trial and download links',
            onTap: () => _open(Uri.parse(_websiteUrl)),
          ),
          _actionTile(
            context,
            icon: Icons.support_agent_outlined,
            title: 'Contact support',
            subtitle: _supportEmail,
            onTap: () => _open(Uri(scheme: 'mailto', path: _supportEmail)),
          ),
          _actionTile(
            context,
            icon: Icons.privacy_tip_outlined,
            title: 'Privacy policy',
            subtitle: 'How Ginata protects host and guest data',
            onTap: () => _open(Uri.parse('${_websiteUrl}privacy.html')),
          ),
          const SizedBox(height: 22),
          _sectionLabel('ABOUT'),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: theme.cardColor,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: theme.dividerColor.withValues(alpha: 0.4),
              ),
            ),
            child: Row(
              children: [
                Image.asset(
                  'assets/images/brand_mark.png',
                  height: 30,
                  errorBuilder: (_, _, _) =>
                      Icon(Icons.villa, color: GinataColors.primaryOf(context)),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'Ginata Property Management',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 13,
                      color: theme.colorScheme.onSurface,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              foregroundColor: GinataColors.alertTerracotta,
              side: const BorderSide(color: GinataColors.alertTerracotta),
              padding: const EdgeInsets.symmetric(vertical: 13),
            ),
            onPressed: _confirmSignOut,
            icon: const Icon(Icons.logout, size: 18),
            label: const Text('Sign Out'),
          ),
        ],
      ),
    );
  }

  Widget _sectionLabel(String text) {
    return Padding(
      padding: const EdgeInsets.only(left: 4, bottom: 8),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 10.5,
          letterSpacing: 1.2,
          fontWeight: FontWeight.w700,
          color: GinataColors.secondaryOf(context),
        ),
      ),
    );
  }

  Widget _settingsTile(
    BuildContext context, {
    required IconData icon,
    required String title,
    required String subtitle,
    required Widget screen,
  }) {
    return _actionTile(
      context,
      icon: icon,
      title: title,
      subtitle: subtitle,
      onTap: () =>
          Navigator.of(context).push(MaterialPageRoute(builder: (_) => screen)),
    );
  }

  Widget _actionTile(
    BuildContext context, {
    required IconData icon,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: GInteractiveCard(
        onTap: onTap,
        padding: EdgeInsets.zero,
        child: ListTile(
          leading: Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: theme.colorScheme.secondaryContainer.withValues(
                alpha: 0.5,
              ),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, size: 19, color: GinataColors.primary),
          ),
          title: Text(
            title,
            style: TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w600,
              color: theme.colorScheme.onSurface,
            ),
          ),
          subtitle: Text(
            subtitle,
            style: TextStyle(
              fontSize: 11,
              color: theme.colorScheme.onSurface.withValues(alpha: 0.6),
            ),
          ),
          trailing: Icon(
            Icons.chevron_right,
            size: 20,
            color: theme.colorScheme.onSurface.withValues(alpha: 0.35),
          ),
        ),
      ),
    );
  }
}
