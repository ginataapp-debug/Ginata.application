import 'package:flutter/material.dart';

enum Tool {
  share('Share homes', Icons.ios_share, 'Quick actions'),
  tasks('Team tasks', Icons.task_alt, 'Quick actions'),
  messages('Messages', Icons.chat_bubble_outline, 'Quick actions'),
  tracker('Stay Tracker', Icons.track_changes, 'Hosting'),
  checkins('Guest Check-ins', Icons.how_to_reg_outlined, 'Hosting'),
  permissions('Team & Permissions', Icons.groups_outlined, 'Hosting'),
  finance(
    'Finances & Expenses',
    Icons.account_balance_wallet_outlined,
    'Money',
  ),
  invoices('Invoice Studio', Icons.receipt_long_outlined, 'Money'),
  reports('Financial Reports', Icons.insights_outlined, 'Money'),
  brand('Host Profile & Brand Studio', Icons.palette_outlined, 'Workspace'),
  organisation('Organisation & Branding', Icons.store_outlined, 'Workspace'),
  subscription(
    'Subscription & Billing',
    Icons.workspace_premium_outlined,
    'Workspace',
  ),
  settings('Settings', Icons.settings_outlined, 'Workspace'),
  guide('Quick start guide', Icons.play_circle_outline, 'Workspace'),
  admin(
    'Super Admin Console',
    Icons.admin_panel_settings_outlined,
    'Workspace',
  ),
  logout('Sign Out', Icons.logout, 'Account'),
  alerts('Notifications', Icons.notifications_outlined, 'Account');

  const Tool(this.title, this.icon, this.group);
  final String title, group;
  final IconData icon;
}

class WorkspaceMenu extends StatefulWidget {
  const WorkspaceMenu({
    super.key,
    required this.name,
    required this.admin,
    required this.unread,
  });
  final String name;
  final bool admin;
  final int unread;
  @override
  State<WorkspaceMenu> createState() => _WorkspaceMenuState();
}

class _WorkspaceMenuState extends State<WorkspaceMenu> {
  String query = '';
  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final sections = <String, List<Tool>>{};
    for (final tool in Tool.values) {
      if (tool == Tool.admin && !widget.admin) continue;
      if (tool == Tool.alerts && query.isEmpty) continue;
      final keywords = switch (tool) {
        Tool.brand => 'document styles logo profile',
        Tool.share => 'property properties listings whatsapp',
        Tool.tasks => 'cleaners staff maintenance',
        Tool.permissions => 'invite staff',
        Tool.messages => 'templates replies',
        _ => '',
      };
      if ('${tool.title} ${tool.group} $keywords'.toLowerCase().contains(
        query,
      )) {
        (sections[tool.group] ??= []).add(tool);
      }
    }
    void select(Tool t) => Navigator.pop(context, t);
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: ListView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: const EdgeInsets.fromLTRB(18, 0, 18, 26),
          children: [
            Container(
              decoration: BoxDecoration(
                color: colors.primaryContainer,
                borderRadius: BorderRadius.circular(24),
              ),
              padding: const EdgeInsets.fromLTRB(18, 16, 6, 16),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Workspace',
                          style: TextStyle(
                            color: colors.onPrimaryContainer,
                            fontSize: 13,
                          ),
                        ),
                        Text(
                          widget.name,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 23,
                            fontWeight: FontWeight.bold,
                            color: colors.onPrimaryContainer,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Notifications',
                    onPressed: () => select(Tool.alerts),
                    icon: Badge.count(
                      count: widget.unread,
                      isLabelVisible: widget.unread > 0,
                      child: Icon(
                        Tool.alerts.icon,
                        color: colors.onPrimaryContainer,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Settings',
                    onPressed: () => select(Tool.settings),
                    icon: Icon(
                      Icons.settings_outlined,
                      color: colors.onPrimaryContainer,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            TextField(
              onChanged: (s) => setState(() => query = s.trim().toLowerCase()),
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.search),
                hintText: 'Search tools',
              ),
            ),
            if (sections.isEmpty)
              const Padding(
                padding: EdgeInsets.all(20),
                child: Text('No matching tools. Try another name.'),
              ),
            for (final group in sections.entries) ...[
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 20, 4, 8),
                child: Text(
                  group.key,
                  style: Theme.of(context).textTheme.titleSmall,
                ),
              ),
              if (group.key == 'Quick actions' &&
                  MediaQuery.textScalerOf(context).scale(14) < 18 &&
                  MediaQuery.sizeOf(context).width >= 350)
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (final tool in group.value)
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 3),
                          child: FilledButton.tonal(
                            style: FilledButton.styleFrom(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 5,
                                vertical: 14,
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(18),
                              ),
                            ),
                            onPressed: () => select(tool),
                            child: Column(
                              children: [
                                Icon(tool.icon),
                                const SizedBox(height: 8),
                                Text(
                                  tool.title,
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(fontSize: 13),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                  ],
                )
              else
                Material(
                  borderRadius: BorderRadius.circular(20),
                  clipBehavior: Clip.antiAlias,
                  color: colors.surfaceContainerLow,
                  child: Column(
                    children: [
                      for (final tool in group.value)
                        ListTile(
                          leading: Icon(
                            tool.icon,
                            color: tool == Tool.logout
                                ? colors.error
                                : colors.primary,
                          ),
                          title: Text(tool.title),
                          trailing: const Icon(Icons.chevron_right),
                          onTap: () => select(tool),
                        ),
                    ],
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }
}
