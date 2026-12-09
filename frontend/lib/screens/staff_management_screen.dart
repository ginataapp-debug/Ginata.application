import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/api_service.dart';
import '../theme/ginata_theme.dart';
import 'subscription_screen.dart';

const Map<String, String> _roleLabels = {
  'owner': 'Owner',
  'manager': 'Manager',
  'staff': 'Staff',
  'accountant': 'Accountant',
  'viewer': 'Viewer',
};

const Map<String, String> _permissionLabels = {
  'properties': 'Properties',
  'reservations': 'Bookings & calendar',
  'guests': 'Guests & check-ins',
  'finances': 'Finances & expenses',
  'reports': 'Reports & exports',
  'messages': 'Guest messages',
  'documents': 'Invoices & documents',
  'settings': 'Organisation settings',
};

/// Team management: invite staff, set roles and permissions, and revoke access.
/// Staff accounts are a Premium entitlement enforced by the backend.
class StaffManagementScreen extends StatefulWidget {
  const StaffManagementScreen({super.key});

  @override
  State<StaffManagementScreen> createState() => _StaffManagementScreenState();
}

class _StaffManagementScreenState extends State<StaffManagementScreen> {
  List<dynamic> _members = [];
  List<dynamic> _invites = [];
  Set<String> _availablePermissions = _permissionLabels.keys.toSet();
  bool _staffEntitled = true;
  bool _loading = true;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data = await ApiService.fetchStaff();
      final entitlements = Map<String, dynamic>.from(
        (data['entitlements'] as Map?) ?? const {},
      );
      final permissions = (entitlements['permissions'] as List?) ?? const [];
      if (!mounted) return;
      setState(() {
        _members = (data['members'] as List?) ?? const [];
        _invites = (data['invites'] as List?) ?? const [];
        _staffEntitled = entitlements['staff_accounts'] == true;
        if (permissions.isNotEmpty) {
          _availablePermissions = permissions.map((e) => '$e').toSet();
        }
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error.toString().replaceAll('Exception: ', '');
        _loading = false;
      });
    }
  }

  void _notice(String message, {bool error = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          backgroundColor: error
              ? GinataColors.alertTerracotta
              : GinataColors.primary,
        ),
      );
  }

  Future<void> _invite() async {
    final result = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (ctx) => _StaffInviteDialog(permissions: _availablePermissions),
    );
    if (result == null) return;
    setState(() => _busy = true);
    try {
      final invite = await ApiService.inviteStaffMember(
        email: '${result['email']}',
        fullName: '${result['full_name']}',
        role: '${result['role']}',
        permissions: (result['permissions'] as List).map((e) => '$e').toList(),
      );
      final url = '${invite['invite_url'] ?? ''}';
      if (url.isNotEmpty) {
        await Clipboard.setData(ClipboardData(text: url));
      }
      _notice(
        url.isNotEmpty
            ? 'Invitation sent. The secure invite link was copied to your clipboard.'
            : 'Invitation sent.',
      );
      await _load();
    } catch (error) {
      _notice(error.toString().replaceAll('Exception: ', ''), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _editMember(Map<String, dynamic> member) async {
    final result = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (ctx) =>
          _StaffEditDialog(member: member, permissions: _availablePermissions),
    );
    if (result == null) return;
    setState(() => _busy = true);
    try {
      await ApiService.updateStaffMember('${member['id']}', result);
      _notice('Team member updated.');
      await _load();
    } catch (error) {
      _notice(error.toString().replaceAll('Exception: ', ''), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _deactivate(Map<String, dynamic> member) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Remove team member?'),
        content: Text(
          '${member['full_name']} will lose access immediately. Their historical '
          'activity and records remain in your organisation.',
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
            child: const Text('Remove access'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    setState(() => _busy = true);
    try {
      await ApiService.deactivateStaffMember('${member['id']}');
      _notice('Team member removed.');
      await _load();
    } catch (error) {
      _notice(error.toString().replaceAll('Exception: ', ''), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _revokeInvite(Map<String, dynamic> invite) async {
    setState(() => _busy = true);
    try {
      await ApiService.revokeStaffInvite('${invite['id']}');
      _notice('Invitation revoked.');
      await _load();
    } catch (error) {
      _notice(error.toString().replaceAll('Exception: ', ''), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _copyInvite(Map<String, dynamic> invite) async {
    final url = '${invite['invite_url'] ?? ''}';
    if (url.isEmpty) {
      _notice(
        'The invite link is only available right after sending.',
        error: true,
      );
      return;
    }
    await Clipboard.setData(ClipboardData(text: url));
    _notice('Invite link copied.');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        title: const Text('Team & Permissions'),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            onPressed: _loading ? null : _load,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      floatingActionButton: _staffEntitled && !_loading
          ? FloatingActionButton.extended(
              onPressed: _busy ? null : _invite,
              backgroundColor: GinataColors.primary,
              foregroundColor: Colors.white,
              icon: const Icon(Icons.person_add_alt_1),
              label: const Text('Invite member'),
            )
          : null,
      body: _loading
          ? Center(
              child: CircularProgressIndicator(
                color: GinataColors.primaryOf(context),
              ),
            )
          : _error != null
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.cloud_off_outlined,
                      size: 42,
                      color: GinataColors.secondaryOf(context),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      _error!,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 12,
                        color: GinataColors.textSecondaryOf(context),
                      ),
                    ),
                    const SizedBox(height: 14),
                    FilledButton.icon(
                      onPressed: _load,
                      icon: const Icon(Icons.refresh, size: 16),
                      label: const Text('Try again'),
                    ),
                  ],
                ),
              ),
            )
          : RefreshIndicator(
              onRefresh: _load,
              color: GinataColors.primaryOf(context),
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
                children: [
                  if (!_staffEntitled) ...[
                    _premiumCard(),
                    const SizedBox(height: 16),
                  ],
                  _sectionHeader(
                    'Members',
                    'Owners and staff with access to this organisation.',
                  ),
                  const SizedBox(height: 10),
                  for (final raw in _members)
                    _memberCard(Map<String, dynamic>.from(raw as Map)),
                  if (_invites.isNotEmpty) ...[
                    const SizedBox(height: 22),
                    _sectionHeader(
                      'Pending invitations',
                      'Invitations expire after 7 days. Share the link securely.',
                    ),
                    const SizedBox(height: 10),
                    for (final raw in _invites)
                      _inviteCard(Map<String, dynamic>.from(raw as Map)),
                  ],
                  const SizedBox(height: 22),
                  Text(
                    'Permissions limit what each team member can open. Financial '
                    'exports and organisation settings should only be granted to '
                    'trusted staff. The organisation owner always has full access.',
                    style: TextStyle(
                      fontSize: 10.5,
                      height: 1.5,
                      color: GinataColors.textMutedOf(context),
                    ),
                  ),
                ],
              ),
            ),
    );
  }

  Widget _premiumCard() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: GinataColors.surfaceOf(context),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: GinataColors.brassGold.withValues(alpha: 0.5),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(9),
                decoration: BoxDecoration(
                  color: GinataColors.brassGold.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(
                  Icons.groups_2_outlined,
                  color: GinataColors.brassGold,
                  size: 20,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  'Staff accounts are a Premium feature',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                    color: GinataColors.primaryOf(context),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            'Invite managers, housekeepers and accountants with permissions '
            'scoped to their work. Upgrade to Premium to enable team access.',
            style: TextStyle(
              fontSize: 11.5,
              height: 1.5,
              color: GinataColors.textSecondaryOf(context),
            ),
          ),
          const SizedBox(height: 12),
          FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundColor: GinataColors.primaryOf(context),
              foregroundColor: GinataColors.onPrimaryOf(context),
            ),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const SubscriptionScreen()),
            ),
            icon: const Icon(Icons.workspace_premium_outlined, size: 17),
            label: const Text('View plans'),
          ),
        ],
      ),
    );
  }

  Widget _sectionHeader(String title, String subtitle) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.bold,
            color: GinataColors.primaryOf(context),
          ),
        ),
        const SizedBox(height: 2),
        Text(
          subtitle,
          style: TextStyle(
            fontSize: 11.5,
            color: GinataColors.textSecondaryOf(context),
          ),
        ),
      ],
    );
  }

  Widget _memberCard(Map<String, dynamic> member) {
    final role = '${member['role'] ?? 'staff'}';
    final isOwner = role == 'owner';
    final permissions = ((member['permissions'] as List?) ?? const [])
        .map((value) => _permissionLabels['$value'] ?? '$value')
        .toList();
    final active = member['is_active'] == true;
    final name = '${member['full_name'] ?? 'Team member'}';
    final email = '${member['email'] ?? ''}';
    final initials = name
        .split(' ')
        .where((part) => part.isNotEmpty)
        .take(2)
        .map((part) => part[0].toUpperCase())
        .join();

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: GinataColors.surfaceOf(context),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: GinataColors.outlineVariantOf(context)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CircleAvatar(
            radius: 21,
            backgroundColor: isOwner
                ? GinataColors.primary
                : GinataColors.secondaryContainer,
            child: Text(
              initials.isEmpty ? 'G' : initials,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.bold,
                color: isOwner ? Colors.white : GinataColors.primary,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.bold,
                          color: GinataColors.textPrimaryOf(context),
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: isOwner
                            ? GinataColors.secondaryContainer
                            : GinataColors.surfaceSubduedOf(context),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        (_roleLabels[role] ?? role).toUpperCase(),
                        style: TextStyle(
                          fontSize: 8.5,
                          fontWeight: FontWeight.bold,
                          letterSpacing: 0.4,
                          color: GinataColors.primaryOf(context),
                        ),
                      ),
                    ),
                    if (!active) ...[
                      const SizedBox(width: 6),
                      const Text(
                        'INACTIVE',
                        style: TextStyle(
                          fontSize: 8.5,
                          fontWeight: FontWeight.bold,
                          color: GinataColors.alertTerracotta,
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  email,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11,
                    color: GinataColors.textSecondaryOf(context),
                  ),
                ),
                if (permissions.isNotEmpty && !isOwner) ...[
                  const SizedBox(height: 7),
                  Wrap(
                    spacing: 5,
                    runSpacing: 5,
                    children: [
                      for (final permission in permissions.take(5))
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: GinataColors.surfaceSubduedOf(context),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Text(
                            permission,
                            style: TextStyle(
                              fontSize: 9,
                              color: GinataColors.textSecondaryOf(context),
                            ),
                          ),
                        ),
                      if (permissions.length > 5)
                        Text(
                          '+${permissions.length - 5}',
                          style: TextStyle(
                            fontSize: 9,
                            color: GinataColors.textMutedOf(context),
                          ),
                        ),
                    ],
                  ),
                ],
                if (isOwner) ...[
                  const SizedBox(height: 5),
                  Text(
                    'Full access to every section',
                    style: TextStyle(
                      fontSize: 9.5,
                      color: GinataColors.textMutedOf(context),
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (!isOwner)
            PopupMenuButton<String>(
              enabled: !_busy,
              tooltip: 'Member options',
              onSelected: (value) {
                if (value == 'edit') _editMember(member);
                if (value == 'remove') _deactivate(member);
              },
              itemBuilder: (context) => const [
                PopupMenuItem(
                  value: 'edit',
                  child: ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(Icons.manage_accounts_outlined, size: 18),
                    title: Text('Edit role & permissions'),
                  ),
                ),
                PopupMenuItem(
                  value: 'remove',
                  child: ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(
                      Icons.person_off_outlined,
                      size: 18,
                      color: GinataColors.alertTerracotta,
                    ),
                    title: Text(
                      'Remove access',
                      style: TextStyle(color: GinataColors.alertTerracotta),
                    ),
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }

  Widget _inviteCard(Map<String, dynamic> invite) {
    final status = '${invite['status'] ?? 'pending'}';
    final expires = invite['expires_at'] == null
        ? ''
        : 'Expires ${GinataFormatters.formatDate(DateTime.tryParse('${invite['expires_at']}')?.toLocal())}';
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: GinataColors.surfaceOf(context),
        borderRadius: BorderRadius.circular(13),
        border: Border.all(color: GinataColors.outlineVariantOf(context)),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: GinataColors.warningContainer,
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Icon(
              Icons.mail_outline,
              size: 18,
              color: GinataColors.warningOchre,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${invite['full_name'] ?? invite['email'] ?? 'Invitation'}',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: GinataColors.textPrimaryOf(context),
                  ),
                ),
                Text(
                  [
                    '${invite['email'] ?? ''}',
                    _roleLabels['${invite['role']}'] ?? '${invite['role']}',
                    status,
                    expires,
                  ].where((value) => value.isNotEmpty).join(' · '),
                  style: TextStyle(
                    fontSize: 10.5,
                    color: GinataColors.textSecondaryOf(context),
                  ),
                ),
              ],
            ),
          ),
          if ('${invite['invite_url'] ?? ''}'.isNotEmpty)
            IconButton(
              tooltip: 'Copy invite link',
              onPressed: _busy ? null : () => _copyInvite(invite),
              icon: const Icon(Icons.link, size: 19),
            ),
          IconButton(
            tooltip: 'Revoke invitation',
            onPressed: _busy ? null : () => _revokeInvite(invite),
            icon: const Icon(
              Icons.delete_outline,
              size: 19,
              color: GinataColors.alertTerracotta,
            ),
          ),
        ],
      ),
    );
  }
}

class _StaffInviteDialog extends StatefulWidget {
  final Set<String> permissions;

  const _StaffInviteDialog({required this.permissions});

  @override
  State<_StaffInviteDialog> createState() => _StaffInviteDialogState();
}

class _StaffInviteDialogState extends State<_StaffInviteDialog> {
  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  String _role = 'staff';
  final Set<String> _selected = {'reservations', 'guests'};
  String? _error;

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    super.dispose();
  }

  void _submit() {
    final name = _nameController.text.trim();
    final email = _emailController.text.trim();
    if (name.isEmpty) {
      setState(() => _error = 'Enter the team member\'s name.');
      return;
    }
    if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email)) {
      setState(() => _error = 'Enter a valid email address.');
      return;
    }
    Navigator.pop(context, {
      'full_name': name,
      'email': email,
      'role': _role,
      'permissions': _selected.toList(),
    });
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Invite a team member'),
      content: SizedBox(
        width: 480,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextField(
                controller: _nameController,
                decoration: const InputDecoration(labelText: 'Full name'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _emailController,
                keyboardType: TextInputType.emailAddress,
                decoration: const InputDecoration(labelText: 'Email address'),
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(
                initialValue: _role,
                decoration: const InputDecoration(labelText: 'Role'),
                items: [
                  for (final entry in _roleLabels.entries)
                    if (entry.key != 'owner')
                      DropdownMenuItem(
                        value: entry.key,
                        child: Text(entry.value),
                      ),
                ],
                onChanged: (value) {
                  if (value != null) setState(() => _role = value);
                },
              ),
              const SizedBox(height: 14),
              Text(
                'Permissions',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                  color: GinataColors.primaryOf(context),
                ),
              ),
              const SizedBox(height: 4),
              for (final entry in _permissionLabels.entries)
                if (widget.permissions.contains(entry.key))
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    value: _selected.contains(entry.key),
                    title: Text(
                      entry.value,
                      style: const TextStyle(fontSize: 12),
                    ),
                    onChanged: (checked) {
                      setState(() {
                        if (checked == true) {
                          _selected.add(entry.key);
                        } else {
                          _selected.remove(entry.key);
                        }
                      });
                    },
                  ),
              if (_error != null) ...[
                const SizedBox(height: 8),
                Text(
                  _error!,
                  style: const TextStyle(
                    fontSize: 11.5,
                    color: GinataColors.alertTerracotta,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: GinataColors.primaryOf(context),
            foregroundColor: GinataColors.onPrimaryOf(context),
          ),
          onPressed: _submit,
          child: const Text('Send invitation'),
        ),
      ],
    );
  }
}

class _StaffEditDialog extends StatefulWidget {
  final Map<String, dynamic> member;
  final Set<String> permissions;

  const _StaffEditDialog({required this.member, required this.permissions});

  @override
  State<_StaffEditDialog> createState() => _StaffEditDialogState();
}

class _StaffEditDialogState extends State<_StaffEditDialog> {
  late String _role;
  late Set<String> _selected;
  late bool _active;

  @override
  void initState() {
    super.initState();
    _role = '${widget.member['role'] ?? 'staff'}';
    if (!_roleLabels.containsKey(_role) || _role == 'owner') _role = 'staff';
    _selected = ((widget.member['permissions'] as List?) ?? const [])
        .map((value) => '$value')
        .toSet();
    _active = widget.member['is_active'] != false;
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text('Edit ${widget.member['full_name'] ?? 'member'}'),
      content: SizedBox(
        width: 480,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              DropdownButtonFormField<String>(
                initialValue: _role,
                decoration: const InputDecoration(labelText: 'Role'),
                items: [
                  for (final entry in _roleLabels.entries)
                    if (entry.key != 'owner')
                      DropdownMenuItem(
                        value: entry.key,
                        child: Text(entry.value),
                      ),
                ],
                onChanged: (value) {
                  if (value != null) setState(() => _role = value);
                },
              ),
              const SizedBox(height: 10),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: _active,
                title: const Text(
                  'Account active',
                  style: TextStyle(fontSize: 12),
                ),
                subtitle: const Text(
                  'Inactive members cannot sign in.',
                  style: TextStyle(fontSize: 10.5),
                ),
                onChanged: (value) => setState(() => _active = value),
              ),
              const SizedBox(height: 6),
              Text(
                'Permissions',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                  color: GinataColors.primaryOf(context),
                ),
              ),
              for (final entry in _permissionLabels.entries)
                if (widget.permissions.contains(entry.key))
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    value: _selected.contains(entry.key),
                    title: Text(
                      entry.value,
                      style: const TextStyle(fontSize: 12),
                    ),
                    onChanged: (checked) {
                      setState(() {
                        if (checked == true) {
                          _selected.add(entry.key);
                        } else {
                          _selected.remove(entry.key);
                        }
                      });
                    },
                  ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: GinataColors.primaryOf(context),
            foregroundColor: GinataColors.onPrimaryOf(context),
          ),
          onPressed: () => Navigator.pop(context, {
            'role': _role,
            'permissions': _selected.toList(),
            'is_active': _active,
          }),
          child: const Text('Save changes'),
        ),
      ],
    );
  }
}
