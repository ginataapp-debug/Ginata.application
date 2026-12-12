import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../main.dart';
import '../services/api_service.dart';
import '../services/auth_service.dart';
import '../theme/ginata_theme.dart';
import 'template_settings_screen.dart';

/// Organisation details, plan-aware branding, and account controls.
class OrganizationSettingsScreen extends StatefulWidget {
  const OrganizationSettingsScreen({super.key, this.openBranding = false});
  final bool openBranding;

  @override
  State<OrganizationSettingsScreen> createState() =>
      _OrganizationSettingsScreenState();
}

class _OrganizationSettingsScreenState extends State<OrganizationSettingsScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;
  Map<String, dynamic>? _branding;
  bool _loading = true;
  bool _saving = false;
  String? _error;

  final _name = TextEditingController();
  final _ownerName = TextEditingController();
  final _email = TextEditingController();
  final _phone = TextEditingController();
  final _taxId = TextEditingController();
  final _address = TextEditingController();
  final _city = TextEditingController();
  final _country = TextEditingController();
  final _description = TextEditingController();
  final _paymentDetails = TextEditingController();
  final _initials = TextEditingController();
  final _customColor = TextEditingController();
  String _currency = 'KES';
  String _brandColor = '#003329';
  bool _uploadingLogo = false;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, initialIndex: widget.openBranding ? 1 : 0, vsync: this);
    _load();
  }

  @override
  void dispose() {
    _tabController.dispose();
    for (final controller in [
      _name,
      _ownerName,
      _email,
      _phone,
      _taxId,
      _address,
      _city,
      _country,
      _description,
      _paymentDetails,
      _initials,
      _customColor,
    ]) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final results = await Future.wait([
        ApiService.fetchOrganization(),
        ApiService.fetchBranding(),
      ]);
      final org = Map<String, dynamic>.from(results[0] as Map);
      final branding = Map<String, dynamic>.from(results[1] as Map);
      if (!mounted) return;
      _name.text = '${org['name'] ?? ''}';
      _ownerName.text = '${org['owner_name'] ?? ''}';
      _email.text = '${org['email'] ?? ''}';
      _phone.text = '${org['phone'] ?? ''}';
      _taxId.text = '${org['tax_id'] ?? ''}';
      _address.text = '${org['address'] ?? ''}';
      _city.text = '${org['city'] ?? ''}';
      _country.text = '${org['country'] ?? 'Kenya'}';
      _description.text = '${org['description'] ?? ''}';
      _paymentDetails.text = '${org['payment_details'] ?? ''}';
      _initials.text = '${branding['avatar_initials'] ?? ''}';
      _brandColor = '${branding['brand_color'] ?? '#003329'}';
      _customColor.text = _brandColor;
      _currency = '${org['currency'] ?? 'KES'}';
      setState(() {
        _branding = branding;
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

  Future<void> _saveProfile() async {
    if (_saving) return;
    if (_name.text.trim().isEmpty) {
      _notice('Organisation name is required.', error: true);
      return;
    }
    setState(() => _saving = true);
    try {
      await ApiService.updateOrganization({
        'name': _name.text.trim(),
        'owner_name': _ownerName.text.trim(),
        'email': _email.text.trim(),
        'phone': _phone.text.trim(),
        'tax_id': _taxId.text.trim(),
        'address': _address.text.trim(),
        'city': _city.text.trim(),
        'country': _country.text.trim(),
        'currency': _currency,
        'description': _description.text.trim(),
        'payment_details': _paymentDetails.text.trim(),
      });
      if (!mounted) return;
      _notice('Organisation details saved.');
    } catch (error) {
      _notice(error.toString().replaceAll('Exception: ', ''), error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  bool get _canCustomBranding =>
      _branding?['entitlements']?['custom_branding'] == true;
  bool get _canUploadLogo => _branding?['entitlements']?['logo_upload'] == true;

  Future<void> _saveBranding() async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      await ApiService.updateOrganization({
        'brand_color': _brandColor,
        'avatar_initials': _initials.text.trim().toUpperCase(),
      });
      if (!mounted) return;
      _notice('Branding saved. New documents will use these details.');
      await _load();
    } catch (error) {
      final message = error.toString().replaceAll('Exception: ', '');
      _notice(message, error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _uploadLogo() async {
    if (!_canUploadLogo || _uploadingLogo) return;
    try {
      final picked = await FilePicker.pickFile(type: FileType.image);
      if (picked == null) return;
      setState(() => _uploadingLogo = true);
      final bytes = await picked.readAsBytes();
      final result = await ApiService.uploadOrganizationLogo(
        bytes,
        picked.name,
      );
      if (!mounted) return;
      final logo = ApiService.mediaUrl(result['logo_url'] ?? result['url']);
      setState(() {
        _branding = {...?_branding, 'logo_url': logo};
      });
      _notice('Logo uploaded.');
      await _load();
    } catch (error) {
      _notice(error.toString().replaceAll('Exception: ', ''), error: true);
    } finally {
      if (mounted) setState(() => _uploadingLogo = false);
    }
  }

  Future<void> _removeLogo() async {
    try {
      await ApiService.removeOrganizationLogo();
      if (!mounted) return;
      setState(() {
        _branding = {...?_branding, 'logo_url': null};
      });
      _notice('Logo removed. Existing documents are unchanged.');
    } catch (error) {
      _notice(error.toString().replaceAll('Exception: ', ''), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        title: const Text('Organisation & Branding'),
        bottom: TabBar(
          controller: _tabController,
          labelColor: GinataColors.primaryOf(context),
          unselectedLabelColor: GinataColors.textSecondaryOf(context),
          indicatorColor: GinataColors.primaryOf(context),
          tabs: const [
            Tab(text: 'Profile'),
            Tab(text: 'Branding'),
            Tab(text: 'Account'),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            onPressed: _loading ? null : _load,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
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
                      size: 40,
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
                    const SizedBox(height: 12),
                    FilledButton.icon(
                      onPressed: _load,
                      icon: const Icon(Icons.refresh, size: 16),
                      label: const Text('Try again'),
                    ),
                  ],
                ),
              ),
            )
          : TabBarView(
              controller: _tabController,
              children: [_profileTab(), _brandingTab(), _accountTab()],
            ),
    );
  }

  Widget _profileTab() {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 40),
      children: [
        _sectionCard(
          title: 'Business details',
          subtitle:
              'These details appear on invoices, receipts and guest documents.',
          children: [
            _field(_name, 'Organisation / business name *'),
            const SizedBox(height: 12),
            _field(_ownerName, 'Owner / host name'),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(child: _field(_email, 'Email')),
                const SizedBox(width: 12),
                Expanded(child: _field(_phone, 'Phone')),
              ],
            ),
            const SizedBox(height: 12),
            _field(_taxId, 'KRA PIN / tax ID'),
            const SizedBox(height: 12),
            _field(_address, 'Physical address'),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(child: _field(_city, 'City')),
                const SizedBox(width: 12),
                Expanded(child: _field(_country, 'Country')),
              ],
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: _currency,
              decoration: const InputDecoration(labelText: 'Currency'),
              items: const [
                DropdownMenuItem(
                  value: 'KES',
                  child: Text('KES — Kenyan Shilling'),
                ),
                DropdownMenuItem(value: 'USD', child: Text('USD — US Dollar')),
                DropdownMenuItem(value: 'EUR', child: Text('EUR — Euro')),
                DropdownMenuItem(value: 'GBP', child: Text('GBP — Pound')),
                DropdownMenuItem(
                  value: 'UGX',
                  child: Text('UGX — Ugandan Shilling'),
                ),
                DropdownMenuItem(
                  value: 'TZS',
                  child: Text('TZS — Tanzanian Shilling'),
                ),
              ],
              onChanged: (value) {
                if (value != null) setState(() => _currency = value);
              },
            ),
            const SizedBox(height: 12),
            _field(_description, 'About the business', maxLines: 3),
            const SizedBox(height: 12),
            _field(
              _paymentDetails,
              'Payout / payment instructions',
              maxLines: 3,
              hint: 'M-Pesa Paybill or bank details shown on guest documents.',
            ),
          ],
        ),
        const SizedBox(height: 16),
        SizedBox(
          width: double.infinity,
          child: FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundColor: GinataColors.primaryOf(context),
              foregroundColor: GinataColors.onPrimaryOf(context),
              padding: const EdgeInsets.symmetric(vertical: 14),
            ),
            onPressed: _saving ? null : _saveProfile,
            icon: _saving
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : const Icon(Icons.save_outlined, size: 17),
            label: Text(_saving ? 'Saving...' : 'Save organisation details'),
          ),
        ),
      ],
    );
  }

  Widget _brandingTab() {
    final branding = _branding ?? {};
    final logo = ApiService.mediaUrl(branding['logo_url']);
    final presets = ((branding['preset_colors'] as List?) ?? const [])
        .map((value) => '$value')
        .toList();
    final planName = '${branding['plan_name'] ?? 'Starter'}';

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 40),
      children: [
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: GinataColors.surfaceOf(context),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: GinataColors.outlineVariantOf(context)),
          ),
          child: Row(
            children: [
              Container(
                width: 62,
                height: 62,
                decoration: BoxDecoration(
                  color: _parseColor(_brandColor),
                  borderRadius: BorderRadius.circular(18),
                ),
                clipBehavior: Clip.antiAlias,
                child: logo.isNotEmpty
                    ? Image.network(
                        logo,
                        fit: BoxFit.cover,
                        errorBuilder: (_, _, _) => _initialsView(),
                      )
                    : _initialsView(),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${branding['brand_color'] ?? '#003329'} · $planName plan',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.bold,
                        color: GinataColors.primaryOf(context),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      _canUploadLogo
                          ? 'Upload a square logo for invoices and your profile.'
                          : 'Logo upload is available on Pro and Premium.',
                      style: TextStyle(
                        fontSize: 11,
                        height: 1.4,
                        color: GinataColors.textSecondaryOf(context),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: (_canUploadLogo && !_uploadingLogo)
                    ? _uploadLogo
                    : null,
                icon: _uploadingLogo
                    ? const SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.upload_file, size: 16),
                label: Text(
                  _uploadingLogo
                      ? 'Uploading...'
                      : (_canUploadLogo ? 'Upload logo' : 'Logo (Pro)'),
                ),
              ),
            ),
            if (logo.isNotEmpty) ...[
              const SizedBox(width: 8),
              IconButton(
                tooltip: 'Remove logo',
                onPressed: _removeLogo,
                icon: const Icon(
                  Icons.delete_outline,
                  color: GinataColors.alertTerracotta,
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: 16),
        _sectionCard(
          title: 'Brand colour',
          subtitle: _canCustomBranding
              ? 'Choose a preset or enter any six-digit hex colour.'
              : 'Preset colours are included on every plan. Custom colours require Pro.',
          children: [
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [for (final color in presets) _colorSwatch(color)],
            ),
            const SizedBox(height: 14),
            if (_canCustomBranding)
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _customColor,
                      decoration: const InputDecoration(
                        labelText: 'Custom hex colour',
                        hintText: '#003329',
                        prefixIcon: Icon(Icons.palette_outlined, size: 18),
                      ),
                      onChanged: (value) {
                        if (RegExp(r'^#[0-9A-Fa-f]{6}$').hasMatch(value)) {
                          setState(() => _brandColor = value);
                        }
                      },
                    ),
                  ),
                  const SizedBox(width: 10),
                  Container(
                    width: 46,
                    height: 46,
                    decoration: BoxDecoration(
                      color: _parseColor(_brandColor),
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ],
              )
            else
              Row(
                children: [
                  Icon(
                    Icons.lock_outline,
                    size: 16,
                    color: GinataColors.textMutedOf(context),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'Upgrade to Pro or Premium for a custom brand colour.',
                      style: TextStyle(
                        fontSize: 11,
                        color: GinataColors.textSecondaryOf(context),
                      ),
                    ),
                  ),
                ],
              ),
            const SizedBox(height: 14),
            TextField(
              controller: _initials,
              maxLength: 3,
              textCapitalization: TextCapitalization.characters,
              decoration: const InputDecoration(
                labelText: 'Avatar initials',
                hintText: 'e.g. GK',
                helperText: 'Used when no logo is available.',
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        SizedBox(
          width: double.infinity,
          child: FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundColor: GinataColors.primaryOf(context),
              foregroundColor: GinataColors.onPrimaryOf(context),
              padding: const EdgeInsets.symmetric(vertical: 14),
            ),
            onPressed: _saving ? null : _saveBranding,
            icon: const Icon(Icons.save_outlined, size: 17),
            label: Text(_saving ? 'Saving...' : 'Save branding'),
          ),
        ),
        TextButton.icon(
          icon: const Icon(Icons.receipt_long_outlined),
          label: const Text('Customize invoice and receipt styles'),
          onPressed: () => Navigator.of(context).push<void>(MaterialPageRoute(
            builder: (_) => const TemplateSettingsScreen(),
          )),
        ),
        const SizedBox(height: 12),
        Text(
          'If your plan changes, your uploaded logo and saved colours are preserved. '
          'Only future edits are restricted by your new plan.',
          style: TextStyle(
            fontSize: 10.5,
            height: 1.45,
            color: GinataColors.textMutedOf(context),
          ),
        ),
      ],
    );
  }

  Widget _initialsView() {
    final value = _initials.text.trim().isEmpty
        ? (_name.text.isNotEmpty ? _name.text[0] : 'G')
        : _initials.text.trim().toUpperCase();
    return Center(
      child: Text(
        value,
        style: const TextStyle(
          fontSize: 22,
          fontWeight: FontWeight.bold,
          color: Colors.white,
        ),
      ),
    );
  }

  Widget _colorSwatch(String color) {
    final selected = color.toUpperCase() == _brandColor.toUpperCase();
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: () {
        setState(() {
          _brandColor = color;
          _customColor.text = color;
        });
      },
      child: Container(
        width: 44,
        height: 44,
        decoration: BoxDecoration(
          color: _parseColor(color),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: selected ? GinataColors.brassGold : Colors.transparent,
            width: 3,
          ),
        ),
        child: selected
            ? const Icon(Icons.check, color: Colors.white, size: 18)
            : null,
      ),
    );
  }

  Color _parseColor(String value) {
    final cleaned = value.replaceAll('#', '').trim();
    if (cleaned.length != 6) return GinataColors.primary;
    final parsed = int.tryParse(cleaned, radix: 16);
    if (parsed == null) return GinataColors.primary;
    return Color(0xFF000000 | parsed);
  }

  Widget _accountTab() {
    return FutureBuilder<Map<String, dynamic>>(
      future: ApiService.fetchProfile(),
      builder: (context, snapshot) {
        final profile = snapshot.data ?? const <String, dynamic>{};
        final name = '${profile['full_name'] ?? ApiService.hostName}';
        final email = '${profile['email'] ?? ''}';
        final role = '${profile['role'] ?? 'owner'}';
        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 40),
          children: [
            _sectionCard(
              title: 'Signed-in host',
              subtitle: 'Your account is secured with an opaque session token.',
              children: [
                Row(
                  children: [
                    CircleAvatar(
                      radius: 24,
                      backgroundColor: GinataColors.secondaryContainer,
                      child: Text(
                        name.isEmpty
                            ? 'G'
                            : name
                                  .split(' ')
                                  .where((part) => part.isNotEmpty)
                                  .take(2)
                                  .map((part) => part[0].toUpperCase())
                                  .join(),
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          color: GinataColors.primaryOf(context),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            name,
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.bold,
                              color: GinataColors.primaryOf(context),
                            ),
                          ),
                          Text(
                            email,
                            style: TextStyle(
                              fontSize: 11.5,
                              color: GinataColors.textSecondaryOf(context),
                            ),
                          ),
                        ],
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: GinataColors.secondaryContainer,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        role.toUpperCase(),
                        style: TextStyle(
                          fontSize: 9,
                          fontWeight: FontWeight.bold,
                          color: GinataColors.primaryOf(context),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 16),
            _sectionCard(
              title: 'Privacy & data',
              subtitle:
                  'Your organisation data is isolated and never shared between hosts.',
              children: [
                Text(
                  'Property photos, logos, documents and financial records are stored '
                  'securely. Only members of your organisation can access them. '
                  'You can delete your account and its data at any time.',
                  style: TextStyle(
                    fontSize: 11.5,
                    height: 1.5,
                    color: GinataColors.textSecondaryOf(context),
                  ),
                ),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: _showPrivacyPolicy,
                  icon: const Icon(Icons.privacy_tip_outlined, size: 16),
                  label: const Text('Read privacy policy'),
                ),
              ],
            ),
            const SizedBox(height: 16),
            _sectionCard(
              title: 'Sessions',
              subtitle:
                  'Sign out of every device if you suspect unauthorised access.',
              children: [
                OutlinedButton.icon(
                  onPressed: _logoutAllDevices,
                  icon: const Icon(Icons.devices_other, size: 16),
                  label: const Text('Sign out of all devices'),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: GinataColors.errorContainer.withValues(alpha: 0.45),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: GinataColors.alertTerracotta.withValues(alpha: 0.3),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Delete account',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.bold,
                      color: GinataColors.alertTerracotta,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Permanently removes your host account. If you are the last '
                    'member of your organisation, all of its properties, bookings, '
                    'documents and financial records are deleted. This cannot be undone.',
                    style: TextStyle(
                      fontSize: 11.5,
                      height: 1.5,
                      color: GinataColors.textSecondaryOf(context),
                    ),
                  ),
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: GinataColors.alertTerracotta,
                      side: const BorderSide(
                        color: GinataColors.alertTerracotta,
                      ),
                    ),
                    onPressed: _confirmDeleteAccount,
                    icon: const Icon(Icons.delete_forever_outlined, size: 16),
                    label: const Text('Delete my account'),
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _sectionCard({
    required String title,
    required String subtitle,
    required List<Widget> children,
  }) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: GinataColors.surfaceOf(context),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: GinataColors.outlineVariantOf(context)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.bold,
              color: GinataColors.primaryOf(context),
            ),
          ),
          const SizedBox(height: 2),
          Text(
            subtitle,
            style: TextStyle(
              fontSize: 11,
              height: 1.4,
              color: GinataColors.textSecondaryOf(context),
            ),
          ),
          const SizedBox(height: 14),
          ...children,
        ],
      ),
    );
  }

  Widget _field(
    TextEditingController controller,
    String label, {
    String? hint,
    int maxLines = 1,
  }) {
    return TextField(
      controller: controller,
      maxLines: maxLines,
      decoration: InputDecoration(labelText: label, hintText: hint),
    );
  }

  Future<void> _showPrivacyPolicy() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: GinataColors.surfaceOf(context),
      builder: (ctx) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.8,
        maxChildSize: 0.94,
        builder: (ctx, controller) => ListView(
          controller: controller,
          padding: const EdgeInsets.fromLTRB(22, 0, 22, 32),
          children: [
            Text(
              'Ginata Privacy Policy',
              style: TextStyle(
                fontSize: 19,
                fontWeight: FontWeight.bold,
                color: GinataColors.primaryOf(context),
              ),
            ),
            const SizedBox(height: 10),
            const Text(
              'Ginata processes the information you provide to operate your host '
              'workspace: account details, property and booking records, guest '
              'check-in information, financial records and uploaded media.',
              style: TextStyle(fontSize: 12.5, height: 1.6),
            ),
            SizedBox(height: 12),
            Text(
              'Data is stored in secured cloud infrastructure and isolated by '
              'organisation. Payment receipts are used only to verify subscription '
              'payments. We never sell personal data.',
              style: TextStyle(fontSize: 12.5, height: 1.6),
            ),
            SizedBox(height: 12),
            Text(
              'You may export or delete your data at any time. Deleting your '
              'account removes your organisation records when you are the last '
              'member. Contact support@ginata.app for privacy requests.',
              style: TextStyle(fontSize: 12.5, height: 1.6),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _logoutAllDevices() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Sign out everywhere?'),
        content: const Text(
          'Every active session, including this one, will be signed out.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Sign out everywhere'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await ApiService.logoutAllDevices();
    } catch (_) {
      // The local session is still cleared below.
    }
    await AuthService.logout();
    if (!mounted) return;
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const AppEntryPoint()),
      (route) => false,
    );
  }

  Future<void> _confirmDeleteAccount() async {
    final password = TextEditingController();
    final confirmation = TextEditingController();
    final result = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          bool busy = false;
          String? error;
          return StatefulBuilder(
            builder: (ctx, setInnerState) => AlertDialog(
              title: const Text('Delete account permanently?'),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'This removes your account and, if you are the last member, '
                      'all organisation data. Type DELETE to confirm.',
                      style: TextStyle(fontSize: 12.5, height: 1.5),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: password,
                      obscureText: true,
                      decoration: const InputDecoration(
                        labelText: 'Password (if you have one)',
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: confirmation,
                      textCapitalization: TextCapitalization.characters,
                      decoration: const InputDecoration(
                        labelText: 'Type DELETE',
                      ),
                    ),
                    if (error != null) ...[
                      const SizedBox(height: 10),
                      Text(
                        error!,
                        style: const TextStyle(
                          fontSize: 11.5,
                          color: GinataColors.alertTerracotta,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: busy ? null : () => Navigator.pop(ctx, false),
                  child: const Text('Cancel'),
                ),
                FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: GinataColors.alertTerracotta,
                  ),
                  onPressed: busy
                      ? null
                      : () async {
                          if (confirmation.text.trim() != 'DELETE') {
                            setInnerState(
                              () => error = 'Type DELETE exactly to confirm.',
                            );
                            return;
                          }
                          setInnerState(() {
                            busy = true;
                            error = null;
                          });
                          try {
                            await ApiService.deleteAccount(
                              password: password.text.isEmpty
                                  ? null
                                  : password.text,
                            );
                            if (!ctx.mounted) return;
                            Navigator.pop(ctx, true);
                          } catch (exception) {
                            setInnerState(() {
                              busy = false;
                              error = exception.toString().replaceAll(
                                'Exception: ',
                                '',
                              );
                            });
                          }
                        },
                  child: busy
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Text('Delete permanently'),
                ),
              ],
            ),
          );
        },
      ),
    );
    password.dispose();
    confirmation.dispose();
    if (result != true || !mounted) return;
    await AuthService.logout();
    if (!mounted) return;
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const AppEntryPoint()),
      (route) => false,
    );
  }
}
