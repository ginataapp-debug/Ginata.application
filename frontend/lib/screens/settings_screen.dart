import 'notification_styles.dart';
import '../widgets/ginata_notice.dart';
import 'template_settings_screen.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../services/auth_service.dart';
import '../theme/ginata_theme.dart';
import '../theme/theme_controller.dart';
import '../widgets/profile_avatar_button.dart';
import 'reports_screen.dart';
import 'team_workspace_screen.dart';
import 'subscription_screen.dart';
import 'workspace_tour.dart';

/// Unified workspace settings: appearance, account, billing, team, branding,
/// support and session controls in one place.
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key, this.onSignOut, this.onOpenGuide});

  final Future<void> Function()? onSignOut;
  final VoidCallback? onOpenGuide;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  String _name = 'Host';
  String _email = '';
  String _phone = '';
  bool _loading = true;

  static const _websiteUrl = '${String.fromEnvironment('GINATA_WEB_ORIGIN', defaultValue: 'https://ginata.co.ke')}/';
  static const _supportEmail = 'ginata.app@gmail.com';

  @override
  void initState() {
    super.initState();
    _loadProfile();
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
                color: GinataColors.primaryOf(context).withValues(alpha: 0.1),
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
                          color: GinataColors.textPrimaryOf(context),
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
                            color: GinataColors.textSecondaryOf(context),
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
                            color: GinataColors.textMutedOf(context),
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
                      builder: (_) => const TemplateSettingsScreen(),
                    ),
                  ),
                  icon: Icon(Icons.edit_outlined, color: GinataColors.primaryOf(context)),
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
                  builder: (context, _) => Column(
                    children: [
                      for (final option in GinataAppearance.values)
                        _AppearanceOption(
                          option: option,
                          selected: appearance.appearance == option,
                          onTap: () async {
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
          ValueListenableBuilder<NoticeStyle>(
            valueListenable: NoticePreference.current,
            builder: (context, style, _) => _settingsTile(
              context,
              icon: Icons.cloud_outlined,
              title: 'Notification clouds',
              subtitle: '${style.label} · Preview all 10 styles',
              screen: const NotificationStyles(),
            ),
          ),
          const SizedBox(height: 16),
          _sectionLabel('WORKSPACE'),
          _settingsTile(
            context,
            icon: Icons.palette_outlined,
            title: 'Profile & brand',
            subtitle: 'Business details, document designs and previews',
            screen: const TemplateSettingsScreen(),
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
            title: 'Team operations',
            subtitle: 'Assign properties, manage staff and track work',
            screen: const TeamWorkspaceScreen(),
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
          ListTile(
            leading: const Icon(Icons.play_circle_outline),
            title: const Text('Quick start guide'),
            onTap: widget.onOpenGuide ??
                () => showWorkspaceTour(
                  context,
                  staff: (AuthService.tourProfile?.role ?? 'owner') != 'owner',
                ),
          ),
          _actionTile(
            context,
            icon: Icons.public,
            title: 'Visit Ginata website',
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
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(children: [
                  Icon(Icons.villa_rounded, color: theme.colorScheme.primary),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text('What is Ginata?',
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontFamily: 'Ginata Serif',
                        color: theme.colorScheme.primary,
                      ),
                    ),
                  ),
                ]),
                const SizedBox(height: 10),
                const Text(
                  'Ginata helps you manage short stays. Add your properties and enter each booking to see which nights are available.',
                ),
                const SizedBox(height: 14),
                Text('How payments work', style: theme.textTheme.titleMedium),
                const SizedBox(height: 4),
                const Text(
                  'Guests pay you directly. Record each deposit or payment in Ginata to see what the guest still owes.',
                ),
                const SizedBox(height: 14),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.surfaceContainer,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('Example booking', style: theme.textTheme.labelLarge),
                    const SizedBox(height: 6),
                    const Text('2 nights at KES 5,000 each = KES 10,000'),
                    const Text('Deposit paid to you · KES 3,000'),
                    const Divider(height: 20),
                    Text('Balance due · KES 7,000', style: theme.textTheme.titleMedium?.copyWith(
                      color: theme.colorScheme.primary,
                      fontWeight: FontWeight.bold,
                    )),
                  ]),
                ),
                const SizedBox(height: 14),
                const Text('Ginata only charges you a subscription fee if you choose a paid plan.'),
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
            label: const Text('Sign Out', style: TextStyle(fontFamily: 'Ginata Sans')),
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
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      color: theme.cardColor,
      elevation: 0,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: theme.dividerColor.withValues(alpha: 0.4)),
      ),
      child: ListTile(
        onTap: onTap,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        leading: Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: theme.colorScheme.secondaryContainer.withValues(alpha: 0.5),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(icon, size: 19, color: GinataColors.primaryOf(context)),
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
    );
  }
}

class _AppearanceOption extends StatelessWidget {
  const _AppearanceOption({
    required this.option,
    required this.selected,
    required this.onTap,
  });

  final GinataAppearance option;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final preview = buildGinataTheme(option);
    final colors = preview.colorScheme;
    final description = switch (option) {
      GinataAppearance.classic => 'Cream and forest green',
      GinataAppearance.sage => 'Jade glass and rounded cards',
      GinataAppearance.lagoon => 'Pale aqua, teal outlines and crisp type',
      GinataAppearance.eclipse => 'Black canvas, graphite cards and silver type',
      GinataAppearance.boutique => 'Plum, parchment and serif titles',
    };
    return Semantics(
      selected: selected,
      child: Card(
        margin: const EdgeInsets.only(top: 8),
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(
            color: selected
                ? theme.colorScheme.primary
                : theme.colorScheme.outlineVariant,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: ListTile(
          leading: Container(
            width: 58,
            height: 42,
            padding: const EdgeInsets.all(5),
            decoration: BoxDecoration(
              color: preview.scaffoldBackgroundColor,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: colors.outlineVariant),
            ),
            child: Row(
              children: [
                Container(
                  width: 13,
                  decoration: BoxDecoration(
                    color: colors.primary,
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
                const SizedBox(width: 4),
                Expanded(
                  child: Container(
                    decoration: BoxDecoration(
                      color: colors.surface,
                      borderRadius: BorderRadius.circular(3),
                    ),
                  ),
                ),
              ],
            ),
          ),
          title: Text(option.label, style: TextStyle(
            color: theme.colorScheme.onSurface, fontFamily: preview.appBarTheme.titleTextStyle?.fontFamily,
            fontWeight: FontWeight.w600,
          )),
          subtitle: Text(description),
          trailing: Icon(
            selected ? Icons.check_circle : Icons.radio_button_unchecked,
          ),
          onTap: onTap,
        ),
      ),
    );
  }
}
