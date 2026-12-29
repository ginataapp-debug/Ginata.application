import 'package:flutter/material.dart';
import '../theme/ginata_theme.dart';
import '../theme/ginata_ui.dart';

// The tour measures the actual destination instead of assuming tab widths.
final _tourKeys = <String, GlobalKey>{};
GlobalKey _destinationKey(String route) =>
    _tourKeys.putIfAbsent(route, () => GlobalKey(debugLabel: 'guide $route'));

Rect? tourDestination(String route) {
  final box = _tourKeys[route]?.currentContext?.findRenderObject();
  if (box is! RenderBox || !box.attached || !box.hasSize) return null;
  return box.localToGlobal(Offset.zero) & box.size;
}

/// Navigation mode based on screen width.
enum NavigationMode { mobile, desktop }

NavigationMode _getNavigationMode(BuildContext context) {
  final width = MediaQuery.sizeOf(context).width;
  return width >= 760 && MediaQuery.sizeOf(context).height >= 480
      ? NavigationMode.desktop
      : NavigationMode.mobile;
}

class GinataNavShell extends StatelessWidget {
  const GinataNavShell({
    super.key,
    required this.child,
    required this.screens,
    this.currentRoute = '/',
    this.onRouteChange,
    this.onMoreSelected,
    this.onSettingsSelected,
    this.onAdminSelected,
  });

  /// The main view content (typically an IndexedStack).
  final Widget child;

  /// Map of route paths to screen widgets.
  final Map<String, Widget> screens;

  /// Current active route path.
  final String currentRoute;

  /// Callback when a user selects a menu item.
  final void Function(String)? onRouteChange;
  final VoidCallback? onMoreSelected;
  final VoidCallback? onSettingsSelected;
  final VoidCallback? onAdminSelected;

  @override
  Widget build(BuildContext context) {
    final mode = _getNavigationMode(context);

    final desktop = mode == NavigationMode.desktop;
    return Scaffold(
      body: Row(
        children: [
          if (desktop) ...[
            NavSidebar(
              currentRoute: currentRoute,
              onRouteChanged: onRouteChange ?? (_) {},
              screens: screens,
              onSettingsSelected: onSettingsSelected,
              onAdminSelected: onAdminSelected,
            ),
            const VerticalDivider(width: 1, thickness: 1),
          ],
          // Keep open documents and unsaved edits when the sidebar appears.
          Expanded(key: const ValueKey('workspace'), child: child),
        ],
      ),
      bottomNavigationBar:
          desktop || MediaQuery.viewInsetsOf(context).bottom > 0
          ? null
          : NavMobileBar(
              currentRoute: currentRoute,
              onRouteChanged: onRouteChange ?? (_) {},
              onMoreSelected: onMoreSelected,
              screens: screens,
            ),
    );
  }
}

/// Navigation item definition for sidebar and mobile bar.
class NavItemData {
  const NavItemData({
    required this.route,
    required this.label,
    required this.icon,
    required this.iconActive,
  });

  final String route;
  final String label;
  final IconData icon;
  final IconData iconActive;
}

const List<NavItemData> kNavItems = [
  NavItemData(
    route: '/',
    label: 'Home',
    icon: Icons.dashboard_outlined,
    iconActive: Icons.dashboard,
  ),
  NavItemData(
    route: '/properties',
    label: 'Homes',
    icon: Icons.domain_outlined,
    iconActive: Icons.domain,
  ),
  NavItemData(
    route: '/calendar',
    label: 'Calendar',
    icon: Icons.calendar_month_outlined,
    iconActive: Icons.calendar_month,
  ),
  NavItemData(
    route: '/reservations',
    label: 'Stays',
    icon: Icons.hotel_outlined,
    iconActive: Icons.hotel,
  ),
  NavItemData(
    route: '/finances',
    label: 'Finances',
    icon: Icons.account_balance_wallet_outlined,
    iconActive: Icons.account_balance_wallet,
  ),
];

const List<NavItemData> kSidebarSecondaryNavItems = [
  NavItemData(
    route: '/messages',
    label: 'Messages',
    icon: Icons.chat_bubble_outline,
    iconActive: Icons.chat_bubble,
  ),
  NavItemData(
    route: '/templates',
    label: 'Profile & brand',
    icon: Icons.text_snippet_outlined,
    iconActive: Icons.text_snippet,
  ),
  NavItemData(
    route: '/guest-forms',
    label: 'Guest Check-ins',
    icon: Icons.how_to_reg_outlined,
    iconActive: Icons.how_to_reg,
  ),
  NavItemData(
    route: '/invoices',
    label: 'Invoice Studio',
    icon: Icons.receipt_long_outlined,
    iconActive: Icons.receipt_long,
  ),
  NavItemData(
    route: '/tracker',
    label: 'Stay Tracker',
    icon: Icons.track_changes_outlined,
    iconActive: Icons.track_changes,
  ),
];

/// A desktop sidebar widget with WCAG-compliant high-contrast theme styling.
class NavSidebar extends StatelessWidget {
  const NavSidebar({
    super.key,
    required this.currentRoute,
    required this.onRouteChanged,
    required this.screens,
    this.onSettingsSelected,
    this.onAdminSelected,
  });

  final String currentRoute;
  final void Function(String) onRouteChanged;
  final Map<String, Widget> screens;
  final VoidCallback? onSettingsSelected;
  final VoidCallback? onAdminSelected;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: MediaQuery.sizeOf(context).width < 960 ? 222 : 240,
      color: GinataColors.surfaceOf(context),
      child: Column(
        children: [
          // Header / Logo Area
          Padding(
            padding: const EdgeInsets.all(GinataDesign.spacingMd),
            child: Row(
              children: [
                Icon(
                  GinataFinish.of(context).festive
                      ? Icons.forest_rounded
                      : Icons.villa,
                  color: GinataColors.primaryOf(context),
                  size: 28,
                ),
                const SizedBox(width: GinataDesign.spacingSm),
                Expanded(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      'Ginata',
                      style: TextStyle(
                        fontFamily: GinataFinish.of(context).festive
                            ? 'Ginata Serif'
                            : null,
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 1.2,
                        color: GinataColors.primaryOf(context),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          // Navigation Menu List
          Expanded(
            child: ListView(
              padding: const EdgeInsets.symmetric(
                vertical: GinataDesign.spacingSm,
                horizontal: GinataDesign.spacingSm,
              ),
              children: [
                ...kNavItems.map((item) => _buildMenuItem(context, item)),
                const Padding(
                  padding: EdgeInsets.symmetric(
                    vertical: GinataDesign.spacingSm,
                  ),
                  child: Divider(height: 1),
                ),
                Padding(
                  padding: const EdgeInsets.only(
                    left: GinataDesign.spacingSm,
                    bottom: GinataDesign.spacingXs,
                  ),
                  child: Text(
                    'TOOLS',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 1.0,
                      color: GinataColors.textSecondaryOf(context),
                    ),
                  ),
                ),
                ...kSidebarSecondaryNavItems.map(
                  (item) => _buildMenuItem(context, item),
                ),
              ],
            ),
          ),
          if (onAdminSelected != null)
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: GinataDesign.spacingSm,
              ),
              child: _buildMenuItem(
                context,
                const NavItemData(
                  route: '/admin',
                  label: 'Admin Console',
                  icon: Icons.admin_panel_settings_outlined,
                  iconActive: Icons.admin_panel_settings,
                ),
                onTap: onAdminSelected,
              ),
            ),
          if (onSettingsSelected != null)
            Padding(
              padding: const EdgeInsets.all(GinataDesign.spacingSm),
              child: _buildMenuItem(
                context,
                const NavItemData(
                  route: '/settings',
                  label: 'Settings',
                  icon: Icons.settings_outlined,
                  iconActive: Icons.settings,
                ),
                onTap: onSettingsSelected,
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildMenuItem(
    BuildContext context,
    NavItemData item, {
    VoidCallback? onTap,
  }) {
    final isSelected = currentRoute == item.route;

    final bg = isSelected
        ? GinataColors.primaryContainerOf(context)
        : Colors.transparent;

    final fg = isSelected
        ? GinataColors.onPrimaryContainerOf(context)
        : GinataColors.textPrimaryOf(context);

    return Material(
      color: bg,
      borderRadius: BorderRadius.circular(
        GinataFinish.of(context).radius(GSpace.radiusMd),
      ),
      child: Container(
        margin: const EdgeInsets.only(bottom: 4),
        child: ListTile(
          key: _destinationKey(item.route),
          dense: true,
          leading: Icon(
            isSelected ? item.iconActive : item.icon,
            color: fg,
            size: 20,
          ),
          title: Text(
            item.label,
            style: TextStyle(
              color: fg,
              fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
              fontSize: 14,
            ),
          ),
          onTap: onTap ?? () => onRouteChanged(item.route),
        ),
      ),
    );
  }
}

/// A bottom navigation bar for mobile devices.
class NavMobileBar extends StatelessWidget {
  const NavMobileBar({
    super.key,
    required this.currentRoute,
    required this.onRouteChanged,
    required this.screens,
    this.onMoreSelected,
  });

  final String currentRoute;
  final void Function(String) onRouteChanged;
  final Map<String, Widget> screens;
  final VoidCallback? onMoreSelected;

  @override
  Widget build(BuildContext context) {
    final primaryItems = kNavItems.take(4).toList(growable: false);
    final currentIndex = primaryItems.indexWhere(
      (item) => item.route == currentRoute,
    );
    final moreSelected = currentIndex < 0;

    final festive = GinataFinish.of(context).festive;
    final base = Theme.of(context).colorScheme;
    final scheme = festive
        ? base.copyWith(
            surface: const Color(0xff08362d),
            primary: const Color(0xffffdb91),
            onPrimary: const Color(0xff042c2a),
            onSurface: const Color(0xfffff5de),
            onSurfaceVariant: const Color(0xfff5eddc),
            outlineVariant: const Color(0xffd6b77b),
          )
        : base;
    final duration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 300);
    final selected = moreSelected ? primaryItems.length : currentIndex;
    final items = [
      ...primaryItems,
      const NavItemData(
        route: '/more',
        label: 'More',
        icon: Icons.more_horiz,
        iconActive: Icons.more_horiz,
      ),
    ];
    final compact =
        MediaQuery.sizeOf(context).height < 460 ||
        MediaQuery.textScalerOf(context).scale(11) > 14;
    final narrow = MediaQuery.sizeOf(context).width < 360;
    return SafeArea(
      top: false,
      minimum: EdgeInsets.fromLTRB(
        narrow ? 5 : 12,
        4,
        narrow ? 5 : 12,
        compact ? 4 : 10,
      ),
      child: Align(
        heightFactor: 1,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 450),
          child: Material(
            color: GinataFinish.of(context).festive
                ? scheme.surface
                : GinataFinish.of(context).panel(scheme.surface),
            elevation: 5,
            shadowColor: scheme.primary.withValues(alpha: .32),
            shape: RoundedRectangleBorder(
              side: BorderSide(
                color: scheme.outlineVariant,
                width: festive ? 1.2 : 1,
              ),
              borderRadius: BorderRadius.circular(
                GinataFinish.of(context).radius(compact ? 26 : 32),
              ),
            ),
            clipBehavior: Clip.antiAlias,
            child: NavigationBarTheme(
              data: NavigationBarThemeData(
                labelTextStyle: WidgetStateProperty.resolveWith(
                  (states) => TextStyle(
                    color: scheme.onSurface,
                    fontFamily: GinataFinish.of(context).festive
                        ? 'Ginata Sans'
                        : null,
                    fontSize: narrow ? 10 : 11,
                    fontWeight: states.contains(WidgetState.selected)
                        ? FontWeight.w700
                        : FontWeight.w500,
                  ),
                ),
                iconTheme: WidgetStateProperty.resolveWith(
                  (states) => IconThemeData(
                    color: states.contains(WidgetState.selected)
                        ? scheme.onPrimary
                        : scheme.onSurfaceVariant,
                  ),
                ),
              ),
              child: NavigationBar(
                backgroundColor: Colors.transparent,
                elevation: 0,
                height: compact ? 54 : 68,
                animationDuration: duration,
                indicatorColor: Colors.transparent,
                selectedIndex: selected,
                labelBehavior: compact || MediaQuery.sizeOf(context).width < 310
                    ? NavigationDestinationLabelBehavior.alwaysHide
                    : NavigationDestinationLabelBehavior.alwaysShow,
                onDestinationSelected: (i) {
                  if (i == primaryItems.length) {
                    onMoreSelected?.call();
                  } else {
                    onRouteChanged(items[i].route);
                  }
                },
                destinations: [
                  for (var i = 0; i < items.length; i++)
                    NavigationDestination(
                      key: _destinationKey(items[i].route),
                      tooltip: items[i].label,
                      label: narrow && i == 2 ? "Dates" : items[i].label,
                      icon: AnimatedScale(
                        duration: duration,
                        scale: selected == i ? 1.08 : .9,
                        curve: Curves.easeOutBack,
                        child: AnimatedContainer(
                          duration: duration,
                          width: festive ? (narrow ? 38 : 43) : 36,
                          height: festive ? 34 : 30,
                          decoration: BoxDecoration(
                            color: selected == i && !festive
                                ? scheme.primary
                                : Colors.transparent,
                            gradient: selected == i && festive
                                ? const LinearGradient(
                                    begin: Alignment.topLeft,
                                    end: Alignment.bottomRight,
                                    colors: [
                                      Color(0xffffedbd),
                                      Color(0xffe5b85e),
                                    ],
                                  )
                                : null,
                            borderRadius: BorderRadius.circular(
                              GinataFinish.of(
                                context,
                              ).radius(festive ? 17 : 14),
                            ),
                            border: selected == i && festive
                                ? Border.all(color: const Color(0xffffedc0))
                                : null,
                            boxShadow: selected == i && festive
                                ? const [
                                    BoxShadow(
                                      color: Color(0x44ffcd83),
                                      blurRadius: 8,
                                      offset: Offset(0, 2),
                                    ),
                                  ]
                                : null,
                          ),
                          child: Stack(
                            alignment: Alignment.center,
                            children: [
                              Icon(
                                selected == i
                                    ? items[i].iconActive
                                    : items[i].icon,
                                size: 22,
                              ),
                              if (festive && selected == i)
                                const Positioned(
                                  top: 2,
                                  right: 3,
                                  child: Icon(
                                    Icons.auto_awesome,
                                    size: 9,
                                    color: Color(0xffad2840),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
