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
  brand('Profile & brand', Icons.palette_outlined, 'Workspace'),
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
      if (query.isEmpty && (tool == Tool.alerts || tool == Tool.settings)) continue;
      final keywords = switch (tool) {
        Tool.brand => 'organisation organization branding business document styles logo profile',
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
            if (query.isEmpty) ...[
              const SizedBox(height: 12),
              Row(children: [
                for (final action in [Tool.share, Tool.tasks, Tool.messages])
                  Expanded(child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 2),
                    child: TextButton(
                      style: TextButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 2)),
                      onPressed: () => select(action),
                      child: Column(children: [
                        Icon(action.icon),
                        const SizedBox(height: 6),
                        Text(action.title, textAlign: TextAlign.center, style: const TextStyle(fontSize: 13)),
                      ]),
                    ),
                  )),
              ]),
              const Divider(),
              _item(Tool.brand, select),
              for (final entry in const {
                'Hosting': (Icons.home_work_outlined, 'Guests & team'),
                'Money': (Icons.account_balance_wallet_outlined, 'Money & documents'),
                'Workspace': (Icons.tune_rounded, 'Workspace & plan'),
              }.entries)
                ExpansionTile(
                  tilePadding: const EdgeInsets.symmetric(horizontal: 12),
                  leading: Icon(entry.value.$1),
                  title: Text(entry.value.$2),
                  children: [
                    for (final tool in sections[entry.key] ?? <Tool>[])
                      if (tool != Tool.brand) _item(tool, select),
                  ],
                ),
              _item(Tool.logout, select),
            ] else
              for (final group in sections.values)
                for (final tool in group) _item(tool, select),
          ],
        ),
      ),
    );
  }

  Widget _item(Tool tool, void Function(Tool) select) {
    final colors = Theme.of(context).colorScheme;
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 12),
      leading: Icon(tool.icon, color: tool == Tool.logout ? colors.error : colors.primary),
      title: Text(tool.title),
      trailing: const Icon(Icons.chevron_right, size: 20),
      onTap: () => select(tool),
    );
  }
}
