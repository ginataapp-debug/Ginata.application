import '../widgets/profile_avatar_button.dart';
import 'package:flutter/material.dart';
import '../widgets/document_paper.dart';
import '../theme/ginata_theme.dart';
import '../services/api_service.dart';
import '../services/auth_service.dart';
import '../widgets/pdf_viewer.dart';
import 'organization_settings_screen.dart';

class TemplateSettingsScreen extends StatefulWidget {
  const TemplateSettingsScreen({super.key});

  @override
  State<TemplateSettingsScreen> createState() => _TemplateSettingsScreenState();
}

const List<List<String>> _colorPresets = [
  ['Forest & Sage', '#003329', '#466557'],
  ['Midnight & Brass', '#101828', '#B89758'],
  ['Deep Teal & Gold', '#0B3D2E', '#B89758'],
  ['Charcoal & Terracotta', '#1C1C18', '#D92D20'],
  ['Navy & Steel', '#1D2939', '#475467'],
];

const Map<String, String> _fontLabels = {
  'Plus Jakarta Sans': 'Helvetica · Sans (Default)',
  'Helvetica / Arial': 'Helvetica · Sans',
  'Playfair Display': 'Times · Serif',
  'Courier': 'Courier · Monospace',
};

Color _hexToColor(String hex, Color fallback) {
  try {
    var s = hex.trim().replaceFirst('#', '');
    if (s.length == 6) s = 'FF$s';
    return Color(int.parse(s, radix: 16));
  } catch (_) {
    return fallback;
  }
}

class _TemplateSettingsScreenState extends State<TemplateSettingsScreen> {
  final _businessNameCtrl = TextEditingController(text: '');
  final _emailCtrl = TextEditingController(text: '');
  final _phoneCtrl = TextEditingController(text: '');
  final _addressCtrl = TextEditingController(text: '');
  final _cityCtrl = TextEditingController(text: 'Nairobi');
  final _countryCtrl = TextEditingController(text: 'Kenya');

  final _paymentInstructionsCtrl = TextEditingController(text: '');
  final _taxNotesCtrl = TextEditingController(
    text: 'Tax amounts are itemized where applicable.',
  );
  final _footerTextCtrl = TextEditingController(
    text: 'Thank you for staying with us.',
  );

  String _layoutStyle = 'minimalist_luxury';
  String _fontFamily = 'Plus Jakarta Sans';
  String _primaryColor = '#003329';
  String _secondaryColor = '#466557';
  String? _templateId;
  String _logoUrl = '';
  int _section = 0;
  bool _isLoading = true;
  bool _isSaving = false;
  bool _isApplying = false;
  bool _isPreviewing = false;
  bool _sampleReceipt = false;
  String? _settingsLoadError;
  Map<String, String> _savedProfile = {};

  Map<String, String> _profileValues() => {
    'name': _businessNameCtrl.text.trim(),
    'email': _emailCtrl.text.trim(),
    'phone': _phoneCtrl.text.trim(),
    'address': _addressCtrl.text.trim(),
    'city': _cityCtrl.text.trim(),
    'country': _countryCtrl.text.trim(),
  };

  @override
  void initState() {
    super.initState();
    for (final controller in [
      _businessNameCtrl,
      _taxNotesCtrl,
      _footerTextCtrl,
      _paymentInstructionsCtrl,
    ]) {
      controller.addListener(() {
        if (mounted && !_isLoading) setState(() {});
      });
    }
    _loadProfileAndTemplate();
  }

  @override
  void dispose() {
    _businessNameCtrl.dispose();
    _emailCtrl.dispose();
    _phoneCtrl.dispose();
    _addressCtrl.dispose();
    _cityCtrl.dispose();
    _countryCtrl.dispose();
    _paymentInstructionsCtrl.dispose();
    _taxNotesCtrl.dispose();
    _footerTextCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadProfileAndTemplate() async {
    setState(() {
      _isLoading = true;
      _settingsLoadError = null;
    });
    try {
      final org = await ApiService.fetchOrganization();
      if (!mounted) return;
      if (org == null) throw StateError('Business profile unavailable');
      _logoUrl = ApiService.mediaUrl(org['logo_url']);
      _businessNameCtrl.text = org['name'] ?? '';
      _emailCtrl.text = org['email'] ?? '';
      _phoneCtrl.text = org['phone'] ?? '';
      _addressCtrl.text = org['address'] ?? '';
      _cityCtrl.text = org['city'] ?? '';
      _countryCtrl.text = org['country'] ?? '';
      _savedProfile = _profileValues();

      final templates = await ApiService.fetchTemplates();
      if (!mounted) return;
      if (templates.isNotEmpty) {
        final tpl = templates.firstWhere(
          (t) => t['is_default'] == true,
          orElse: () => templates.first,
        );
        _templateId = tpl['id']?.toString();
        _layoutStyle = workspaceLayout(Map<String, dynamic>.from(tpl));
        _fontFamily = (tpl['font_family'] ?? _fontFamily).toString();
        _primaryColor = (tpl['primary_color'] ?? _primaryColor).toString();
        _secondaryColor = (tpl['secondary_color'] ?? _secondaryColor)
            .toString();
        // A cleared note is a saved preference, not a missing field.
        _paymentInstructionsCtrl.text = tpl['payment_instructions'] ?? '';
        _taxNotesCtrl.text = tpl['tax_notes'] ?? '';
        _footerTextCtrl.text = tpl['footer_text'] ?? '';
      }
    } catch (e) {
      _settingsLoadError = '$e';
    }
    if (mounted) {
      setState(() => _isLoading = false);
    }
  }

  Future<void> _changePassword() async {
    final formKey = GlobalKey<FormState>();
    var currentPassword = '';
    var newPassword = '';
    var confirmPassword = '';
    var busy = false;
    String? error;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('Change password'),
          content: SingleChildScrollView(
            child: Form(
              key: formKey,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextFormField(
                    initialValue: currentPassword,
                    obscureText: true,
                    enabled: !busy,
                    onChanged: (value) => currentPassword = value,
                    decoration: const InputDecoration(
                      labelText: 'Current password',
                    ),
                    validator: (value) => value == null || value.isEmpty
                        ? 'Enter your current password'
                        : null,
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    initialValue: newPassword,
                    obscureText: true,
                    enabled: !busy,
                    onChanged: (value) => newPassword = value,
                    decoration: const InputDecoration(
                      labelText: 'New password',
                    ),
                    validator: (value) => value == null || value.length < 10
                        ? 'Use at least 10 characters'
                        : null,
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    initialValue: confirmPassword,
                    obscureText: true,
                    enabled: !busy,
                    onChanged: (value) => confirmPassword = value,
                    decoration: const InputDecoration(
                      labelText: 'Confirm new password',
                    ),
                    validator: (value) =>
                        value != newPassword ? 'Passwords do not match' : null,
                  ),
                  if (error != null) ...[
                    const SizedBox(height: 12),
                    Text(
                      error!,
                      style: const TextStyle(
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
              onPressed: busy ? null : () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: busy
                  ? null
                  : () async {
                      if (!formKey.currentState!.validate()) return;
                      setDialogState(() {
                        busy = true;
                        error = null;
                      });
                      final result = await AuthService.changePassword(
                        currentPassword: currentPassword,
                        newPassword: newPassword,
                      );
                      if (!ctx.mounted) return;
                      if (result['success'] == true) {
                        Navigator.pop(ctx, true);
                      } else {
                        setDialogState(() {
                          busy = false;
                          error =
                              result['message']?.toString() ??
                              'Could not change your password.';
                        });
                      }
                    },
              child: Text(busy ? 'Saving...' : 'Update password'),
            ),
          ],
        ),
      ),
    );
    if (confirmed == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Password updated. Other sessions have been signed out.',
          ),
          backgroundColor: GinataColors.primary,
        ),
      );
    }
  }

  Map<String, dynamic> _templatePayload() => {
    'is_default': true,
    'layout_style': _layoutStyle,
    'font_family': _fontFamily,
    'primary_color': _primaryColor,
    'secondary_color': _secondaryColor,
    'payment_instructions': _paymentInstructionsCtrl.text.trim(),
    'tax_notes': _taxNotesCtrl.text.trim(),
    'footer_text': _footerTextCtrl.text.trim(),
    'header_text': _businessNameCtrl.text.trim(),
  };

  Future<bool> _saveSettings() async {
    if (_isLoading || _isSaving || _settingsLoadError != null) return false;
    final messenger = ScaffoldMessenger.of(context);
    final profile = _profileValues();
    if (profile['name']!.isEmpty) {
      messenger.showSnackBar(
        const SnackBar(
          content: Text('Enter your business name on the Profile tab.'),
        ),
      );
      return false;
    }
    final changes = Map.of(profile)
      ..removeWhere((key, value) => value == _savedProfile[key]);
    final payload = _templatePayload();
    setState(() => _isSaving = true);
    try {
      // Saving a design must not overwrite profile fields edited on another device.
      if (changes.isNotEmpty) {
        await ApiService.updateOrganization(changes);
        _savedProfile = profile;
      }
      if (_templateId != null) {
        await ApiService.updateTemplate(_templateId!, payload);
      } else {
        final created = await ApiService.createTemplate({
          ...payload,
          'name': 'Host Document Template',
          'is_default': true,
        });
        _templateId = created['id']?.toString();
      }

      if (mounted) {
        messenger.showSnackBar(
          const SnackBar(
            content: Text('Host profile and document design saved.'),
            backgroundColor: GinataColors.primary,
          ),
        );
      }
      return true;
    } catch (e) {
      if (mounted) {
        messenger.showSnackBar(
          SnackBar(
            content: Text('Failed to save settings: $e'),
            backgroundColor: GinataColors.alertTerracotta,
          ),
        );
      }
      return false;
    } finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
  }

  Future<void> _previewPdf(String kind) async {
    setState(() => _isPreviewing = true);
    try {
      final bytes = await ApiService.previewDocumentTemplate(
        _templatePayload(),
        kind: kind,
      );
      if (!mounted) return;
      await openPdfViewer(
        context,
        title: kind == 'receipt'
            ? 'Receipt design preview'
            : 'Invoice design preview',
        fileName: '${kind}_design_preview.pdf',
        bytes: bytes,
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Preview failed: $e')));
    } finally {
      if (mounted) setState(() => _isPreviewing = false);
    }
  }

  Future<void> _applyToDocuments() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Apply to existing documents?'),
        content: const Text(
          'This re-renders every archived invoice and receipt PDF with the current '
          'layout, typography and colors. New documents will use this design too.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: GinataColors.primary,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Apply Design'),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true) return;

    setState(() => _isApplying = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      if (!await _saveSettings() || !mounted) return;
      final result = await ApiService.applyTemplateToDocuments(_templateId!);
      if (!mounted) return;
      final count = result['documents_regenerated'] ?? 0;
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            'Design applied — $count archived document${count == 1 ? '' : 's'} regenerated.',
          ),
          backgroundColor: GinataColors.primary,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      messenger.showSnackBar(
        SnackBar(
          content: Text('Could not apply design: $e'),
          backgroundColor: GinataColors.alertTerracotta,
        ),
      );
    } finally {
      if (mounted) setState(() => _isApplying = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        titleSpacing: 16,
        backgroundColor: Colors.transparent,
        elevation: 0,
        title: const FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            'Profile & brand',
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
          ),
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: GinataColors.primary,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              icon: _isSaving
                  ? const SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(
                        color: Colors.white,
                        strokeWidth: 2,
                      ),
                    )
                  : const Icon(Icons.check, size: 16),
              label: Text(
                _isSaving ? 'Saving...' : 'Save',
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                ),
              ),
              onPressed:
                  _isLoading ||
                      _settingsLoadError != null ||
                      _isSaving ||
                      _isApplying
                  ? null
                  : _saveSettings,
            ),
          ),
        ],
      ),
      body: _isLoading
          ? Center(
              child: CircularProgressIndicator(
                color: GinataColors.primaryOf(context),
              ),
            )
          : _settingsLoadError != null
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.cloud_off_outlined,
                      color: GinataColors.alertTerracotta,
                      size: 36,
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'Could not load your settings.',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        color: GinataColors.textPrimaryOf(context),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      _settingsLoadError!,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: GinataColors.textSecondaryOf(context),
                      ),
                    ),
                    const SizedBox(height: 16),
                    ElevatedButton.icon(
                      onPressed: _loadProfileAndTemplate,
                      icon: const Icon(Icons.replay_rounded),
                      label: const Text('Retry'),
                    ),
                  ],
                ),
              ),
            )
          : Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 760),
                child: Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(14, 6, 14, 10),
                      child: SizedBox(
                        width: double.infinity,
                        child: SegmentedButton<int>(
                          showSelectedIcon: false,
                          segments: const [
                            ButtonSegment(value: 0, label: Text('Brand')),
                            ButtonSegment(value: 1, label: Text('Profile')),
                            ButtonSegment(value: 2, label: Text('Preview')),
                          ],
                          selected: {_section},
                          onSelectionChanged: (value) =>
                              setState(() => _section = value.single),
                        ),
                      ),
                    ),
                    Expanded(
                      child: ListView(
                        key: PageStorageKey('studio-$_section'),
                        padding: const EdgeInsets.fromLTRB(14, 4, 14, 60),
                        children: [
                          if (_section != 2) ...[
                            _identityHeader(),
                            const SizedBox(height: 14),
                          ],
                          if (_section == 0) ...[
                            _buildBrandCard(),
                            const SizedBox(height: 14),
                            _buildDocumentDesignCard(),
                          ] else if (_section == 1) ...[
                            ListTile(
                              leading: const Icon(Icons.storefront_outlined),
                              title: const Text('Business & account'),
                              subtitle: const Text(
                                'Currency, tax, payments and privacy',
                              ),
                              trailing: const Icon(Icons.chevron_right),
                              onTap: () => Navigator.of(context).push(
                                MaterialPageRoute(
                                  builder: (_) =>
                                      const OrganizationSettingsScreen(),
                                ),
                              ),
                            ),
                            _buildHostProfileCard(),
                            const SizedBox(height: 14),
                            _buildSecurityCard(),
                          ] else ...[
                            _buildPreviewCard(),
                            const SizedBox(height: 14),
                            _buildApplyCard(),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
    );
  }

  Widget _identityHeader() {
    final colors = Theme.of(context).colorScheme;
    final business = _businessNameCtrl.text.trim();
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        gradient: GinataFinish.of(context).banner,
      ),
      padding: const EdgeInsets.all(18),
      child: Row(
        children: [
          CircleAvatar(
            backgroundColor: colors.surface,
            radius: 29,
            child: ProfileAvatarButton(name: ApiService.hostName, size: 44),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  business.isEmpty ? ApiService.hostName : business,
                  style: TextStyle(
                    fontFamily: 'Ginata Serif',
                    fontSize: 22,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  _section == 0 ? 'Invoices & receipts' : ApiService.hostName,
                  style: TextStyle(fontSize: 14, color: Colors.white),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSecurityCard() {
    return _sectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _sectionLabel('ACCOUNT SECURITY'),
          const SizedBox(height: 6),
          Text(
            'Update your sign-in password. Other active sessions will be revoked.',
            style: TextStyle(
              fontSize: 12,
              color: GinataColors.textSecondaryOf(context),
            ),
          ),
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: _changePassword,
              icon: const Icon(Icons.lock_reset_outlined),
              label: const Text('Change password'),
            ),
          ),
        ],
      ),
    );
  }

  Widget _sectionCard({required Widget child}) {
    return Container(
      padding: EdgeInsets.all(MediaQuery.sizeOf(context).width < 420 ? 12 : 20),
      decoration: BoxDecoration(
        color: GinataColors.surfaceOf(context),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: GinataColors.outlineVariant.withValues(alpha: 0.12),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 12,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: child,
    );
  }

  Widget _sectionLabel(String text) {
    return Text(
      text,
      style: TextStyle(
        fontSize: 10,
        fontWeight: FontWeight.bold,
        letterSpacing: 1.2,
        color: GinataColors.secondaryOf(context),
      ),
    );
  }

  Widget _buildBrandCard() {
    return _sectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _sectionLabel('WORKSPACE LOGO'),
          const SizedBox(height: 12),
          Row(
            children: [
              Container(
                width: 74,
                height: 60,
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: GinataColors.surfaceSubduedOf(context),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: GinataColors.surfaceContainerHighOf(context),
                  ),
                ),
                alignment: Alignment.center,
                child: _logoUrl.isEmpty
                    ? const Icon(Icons.storefront_outlined)
                    : Image.network(
                        _logoUrl,
                        fit: BoxFit.contain,
                        errorBuilder: (_, _, _) =>
                            const Icon(Icons.broken_image_outlined),
                      ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _logoUrl.isEmpty
                          ? 'Add your business logo'
                          : 'Your business logo',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                        color: GinataColors.primaryOf(context),
                      ),
                    ),
                    SizedBox(height: 2),
                    Text(
                      'Used on new invoices and receipts.',
                      style: TextStyle(
                        fontSize: 11,
                        color: GinataColors.textSecondaryOf(context),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          TextButton.icon(
            icon: const Icon(Icons.edit_outlined),
            label: const Text('Edit business identity'),
            onPressed: () async {
              await Navigator.of(context).push<void>(
                MaterialPageRoute(
                  builder: (_) =>
                      const OrganizationSettingsScreen(openBranding: true),
                ),
              );
              if (!mounted) return;
              try {
                final org = await ApiService.fetchOrganization();
                if (mounted) {
                  setState(
                    () => _logoUrl = ApiService.mediaUrl(org?['logo_url']),
                  );
                }
              } catch (_) {
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Could not check for a new logo.'),
                    ),
                  );
                }
              }
            },
          ),
        ],
      ),
    );
  }

  Widget _designPicker() => DocumentStylePicker(
    value: _layoutStyle,
    allowDefault: false,
    template: _templatePayload(),
    onChanged: (style) => setState(() => _layoutStyle = style),
  );

  Widget _buildPreviewCard() {
    final now = DateTime.now().toIso8601String();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _designPicker(),
        const SizedBox(height: 8),
        Wrap(
          alignment: WrapAlignment.center,
          spacing: 8,
          runSpacing: 6,
          children: [
            for (final kind in ['invoice', 'receipt'])
              OutlinedButton.icon(
                onPressed: _isPreviewing ? null : () => _previewPdf(kind),
                icon: const Icon(Icons.picture_as_pdf_outlined, size: 18),
                label: Text('Preview $kind PDF'),
              ),
          ],
        ),
        const SizedBox(height: 12),
        SegmentedButton<bool>(
          showSelectedIcon: false,
          segments: const [
            ButtonSegment(value: false, label: Text('Invoice')),
            ButtonSegment(value: true, label: Text('Receipt')),
          ],
          selected: {_sampleReceipt},
          onSelectionChanged: (value) =>
              setState(() => _sampleReceipt = value.single),
        ),
        const SizedBox(height: 8),
        const Text(
          'Sample only · Save to set the workspace default.',
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 12),
        DocumentPaper(
          layout: _layoutStyle,
          template: _templatePayload(),
          receipt: _sampleReceipt,
          organization: {'name': _businessNameCtrl.text, 'logo_url': _logoUrl},
          data: {
            'issue_date': now,
            'due_date': now,
            'invoice_number': 'PREVIEW-001',
            'receipt_number': 'PREVIEW-001',
            'receipt_date': now,
            'issued_to_name': 'Sample Guest',
            'amount_received': 103000,
            'payment_method': 'bank_transfer',
            'remaining_balance': 0,
            'billing_name': 'Sample Guest',
            'status': 'draft',
            'currency': 'KES',
            'line_items': [
              {
                'description': 'Accommodation: 4 nights',
                'quantity': 4,
                'unit_price': 25000,
                'total_amount': 100000,
              },
              {
                'description': 'Cleaning and turnover',
                'quantity': 1,
                'unit_price': 4000,
                'total_amount': 4000,
              },
            ],
            'subtotal': 104000,
            'tax_total': 0,
            'discount_total': 1000,
            'grand_total': 103000,
            'amount_paid': 0,
            'balance_due': 103000,
          },
        ),
      ],
    );
  }

  Widget _buildHostProfileCard() {
    return _sectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _sectionLabel('BUSINESS CONTACT'),
          const SizedBox(height: 12),
          TextFormField(
            controller: _businessNameCtrl,
            decoration: const InputDecoration(labelText: 'Business name *'),
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: _emailCtrl,
            decoration: const InputDecoration(labelText: 'Contact email *'),
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: _phoneCtrl,
            decoration: const InputDecoration(labelText: 'Contact phone *'),
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: _addressCtrl,
            decoration: const InputDecoration(labelText: 'Business address'),
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: _cityCtrl,
            decoration: const InputDecoration(labelText: 'City *'),
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: _countryCtrl,
            decoration: const InputDecoration(labelText: 'Country *'),
          ),
        ],
      ),
    );
  }

  Widget _brandPalette() {
    final scheme = Theme.of(context).colorScheme;
    final primary = documentInk(_primaryColor, const Color(0xff003329));
    final secondary = documentInk(_secondaryColor, const Color(0xff466557));
    final adjusted =
        secondary != _hexToColor(_secondaryColor, secondary) ||
        primary != _hexToColor(_primaryColor, primary);
    final duration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 180);
    Widget sample(String label, String detail) => AnimatedContainer(
      key: ValueKey('sample-$label'),
      duration: duration,
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: primary.withValues(alpha: .28)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AnimatedContainer(height: 5, duration: duration, color: primary),
          const SizedBox(height: 6),
          Text(
            label,
            style: TextStyle(
              color: primary,
              fontSize: 14,
              fontWeight: FontWeight.w700,
            ),
          ),
          Text(detail, style: TextStyle(color: secondary, fontSize: 12)),
        ],
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Brand colours', style: Theme.of(context).textTheme.titleSmall),
        const SizedBox(height: 8),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: sample('Invoice', 'Balance due')),
            const SizedBox(width: 8),
            Expanded(child: sample('Receipt', 'Amount paid')),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          '$_primaryColor  /  $_secondaryColor',
          semanticsLabel:
              'Selected colours $_primaryColor and $_secondaryColor',
          style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 12),
        ),
        const SizedBox(height: 8),
        LayoutBuilder(
          builder: (context, constraints) {
            final cols =
                (constraints.maxWidth /
                        (MediaQuery.textScalerOf(context).scale(136) + 8))
                    .floor()
                    .clamp(1, 3);
            final width = (constraints.maxWidth - 8 * (cols - 1)) / cols;
            return Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final preset in _colorPresets)
                  SizedBox(width: width, child: _paletteChoice(preset, scheme)),
              ],
            );
          },
        ),
        if (adjusted) ...[
          const SizedBox(height: 8),
          Text(
            'Pale colours use darker ink on paper for readability. Your selected colours are saved unchanged.',
            style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 12),
          ),
        ],
      ],
    );
  }

  Widget _paletteChoice(List<String> preset, ColorScheme scheme) {
    final name = preset[0];
    final selected =
        _primaryColor.toUpperCase() == preset[1] &&
        _secondaryColor.toUpperCase() == preset[2];
    return Semantics(
      selected: selected,
      button: true,
      child: Material(
        color: selected ? scheme.primaryContainer : scheme.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(
            color: selected ? scheme.primary : scheme.outlineVariant,
            width: selected ? 2 : 1,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => setState(() {
            _primaryColor = preset[1];
            _secondaryColor = preset[2];
          }),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
              child: Row(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(7),
                    child: Row(
                      children: [
                        for (final hex in preset.skip(1))
                          Container(
                            width: 14,
                            height: 28,
                            color: _hexToColor(hex, scheme.primary),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      name,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: selected
                            ? FontWeight.w700
                            : FontWeight.w500,
                        color: selected
                            ? scheme.onPrimaryContainer
                            : scheme.onSurface,
                      ),
                    ),
                  ),
                  if (selected)
                    Icon(
                      Icons.check_circle_rounded,
                      size: 18,
                      color: scheme.onPrimaryContainer,
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildDocumentDesignCard() {
    return _sectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _sectionLabel('DOCUMENT DESIGN & PAYMENT INSTRUCTIONS'),
          TextButton.icon(
            onPressed: () => setState(() {
              _layoutStyle = 'minimalist_luxury';
              _fontFamily = 'Plus Jakarta Sans';
              _primaryColor = '#003329';
              _secondaryColor = '#466557';
            }),
            icon: const Icon(Icons.restore, size: 16),
            label: const Text('Restore original design'),
          ),
          const SizedBox(height: 12),
          _designPicker(),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            isExpanded: true,
            key: ValueKey('font-$_fontFamily'),
            initialValue: _fontFamily,
            decoration: const InputDecoration(labelText: 'Typography'),
            items: _fontLabels.entries
                .map(
                  (e) => DropdownMenuItem(
                    value: e.key,
                    child: Text(e.value, style: const TextStyle(fontSize: 13)),
                  ),
                )
                .toList(),
            onChanged: (v) =>
                setState(() => _fontFamily = v ?? 'Plus Jakarta Sans'),
          ),
          const SizedBox(height: 16),
          _brandPalette(),
          const SizedBox(height: 16),
          TextFormField(
            controller: _paymentInstructionsCtrl,
            maxLines: 2,
            decoration: const InputDecoration(
              labelText: 'Payment Instructions (M-Pesa Paybill / Bank Wire) *',
              hintText: 'e.g. M-Pesa Paybill 247247, Acc GINATA-STAY',
            ),
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: _taxNotesCtrl,
            decoration: const InputDecoration(
              labelText: 'Tax Notes & Legal Disclaimer',
              hintText: 'Optional tax information',
            ),
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: _footerTextCtrl,
            decoration: const InputDecoration(
              labelText: 'Document Footer Message',
              hintText: 'Thank you for staying with Ginata.',
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildApplyCard() {
    return _sectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _sectionLabel('APPLY DESIGN'),
          const SizedBox(height: 6),
          Text(
            'Save this design and refresh every archived invoice and receipt PDF. Financial amounts are unchanged.',
            style: TextStyle(
              fontSize: 12,
              color: GinataColors.textSecondaryOf(context),
            ),
          ),
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: _isApplying || _isSaving ? null : _applyToDocuments,
              style: ElevatedButton.styleFrom(
                backgroundColor: GinataColors.primary,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              icon: _isApplying
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        color: Colors.white,
                        strokeWidth: 2,
                      ),
                    )
                  : const Icon(Icons.auto_awesome, size: 18),
              label: Text(
                _isApplying
                    ? 'Applying...'
                    : 'Apply to Current Invoices & Receipts',
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
