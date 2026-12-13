import '../widgets/profile_avatar_button.dart';
import 'package:flutter/material.dart';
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

const Map<String, String> _layoutLabels = {
  'minimalist_luxury': 'Minimalist Luxury (Default)',
  'classic_monograph': 'Classic Monograph',
  'modern_corporate': 'Modern Corporate',
};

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
  String _currency = 'KES';
  int _section = 0;
  bool _isLoading = true;
  bool _isSaving = false;
  bool _isApplying = false;
  bool _isPreviewing = false;
  String? _settingsLoadError;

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
      if (org != null) {
        _logoUrl = ApiService.mediaUrl(org['logo_url']);
        _currency = org['currency']?.toString() ?? 'KES';
        _businessNameCtrl.text = org['name'] ?? _businessNameCtrl.text;
        _emailCtrl.text = org['email'] ?? _emailCtrl.text;
        _phoneCtrl.text = org['phone'] ?? _phoneCtrl.text;
        _addressCtrl.text = org['address'] ?? _addressCtrl.text;
        _cityCtrl.text = org['city'] ?? _cityCtrl.text;
        _countryCtrl.text = org['country'] ?? _countryCtrl.text;
      }

      final templates = await ApiService.fetchTemplates();
      if (!mounted) return;
      if (templates.isNotEmpty) {
        final tpl = templates.firstWhere(
          (t) => t['is_default'] == true,
          orElse: () => templates.first,
        );
        _templateId = tpl['id']?.toString();
        _layoutStyle = (tpl['layout_style'] ?? _layoutStyle).toString();
        _fontFamily = (tpl['font_family'] ?? _fontFamily).toString();
        _primaryColor = (tpl['primary_color'] ?? _primaryColor).toString();
        _secondaryColor = (tpl['secondary_color'] ?? _secondaryColor)
            .toString();
        if (tpl['payment_instructions'] != null &&
            tpl['payment_instructions'].toString().isNotEmpty) {
          _paymentInstructionsCtrl.text = tpl['payment_instructions'];
        }
        if (tpl['tax_notes'] != null &&
            tpl['tax_notes'].toString().isNotEmpty) {
          _taxNotesCtrl.text = tpl['tax_notes'];
        }
        if (tpl['footer_text'] != null &&
            tpl['footer_text'].toString().isNotEmpty) {
          _footerTextCtrl.text = tpl['footer_text'];
        }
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
                    decoration: const InputDecoration(labelText: 'Current password'),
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
                    decoration: const InputDecoration(labelText: 'New password'),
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
                    decoration: const InputDecoration(labelText: 'Confirm new password'),
                    validator: (value) => value != newPassword
                        ? 'Passwords do not match'
                        : null,
                  ),
                  if (error != null) ...[
                    const SizedBox(height: 12),
                    Text(error!, style: const TextStyle(color: GinataColors.alertTerracotta)),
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
                          error = result['message']?.toString() ??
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
          content: Text('Password updated. Other sessions have been signed out.'),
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
    setState(() => _isSaving = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ApiService.updateOrganization({
        'name': _businessNameCtrl.text.trim(),
        'email': _emailCtrl.text.trim(),
        'phone': _phoneCtrl.text.trim(),
        'address': _addressCtrl.text.trim(),
        'city': _cityCtrl.text.trim(),
        'country': _countryCtrl.text.trim(),
        'currency': _currency,
      });

      final payload = _templatePayload();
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
        title: kind == 'receipt' ? 'Receipt design preview' : 'Invoice design preview',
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
            'Host Profile & Brand Studio',
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
          ),
        ),
        actions: [
          IconButton(
            icon: Icon(Icons.refresh, color: GinataColors.primaryOf(context)),
            tooltip: 'Reload',
            onPressed: _loadProfileAndTemplate,
          ),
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
              onPressed: _isSaving || _isApplying ? null : _saveSettings,
            ),
          ),
        ],
      ),
      body: _isLoading
          ? Center(
              child: CircularProgressIndicator(color: GinataColors.primaryOf(context)),
            )
          : _settingsLoadError != null
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.cloud_off_outlined, color: GinataColors.alertTerracotta, size: 36),
                    const SizedBox(height: 12),
                    Text(
                      'Could not load your settings.',
                      style: TextStyle(fontWeight: FontWeight.bold, color: GinataColors.textPrimaryOf(context)),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      _settingsLoadError!,
                      textAlign: TextAlign.center,
                      style: TextStyle(color: GinataColors.textSecondaryOf(context)),
                    ),
                    const SizedBox(height: 16),
                    ElevatedButton.icon(
                      onPressed: _loadProfileAndTemplate,
                      icon: const Icon(Icons.refresh),
                      label: const Text('Retry'),
                    ),
                  ],
                ),
              ),
            )
          : Center(child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 760),
              child: Column(children: [
                Padding(padding: const EdgeInsets.fromLTRB(14, 6, 14, 10),
                  child: SizedBox(width: double.infinity, child: SegmentedButton<int>(
                    showSelectedIcon: false,
                    segments: const [
                      ButtonSegment(value: 0, label: Text('Brand')),
                      ButtonSegment(value: 1, label: Text('Profile')),
                      ButtonSegment(value: 2, label: Text('Preview')),
                    ],
                    selected: {_section},
                    onSelectionChanged: (value) => setState(() => _section = value.single),
                  )),
                ),
                Expanded(child: ListView(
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
                      _buildSecurityCard(),
                      const SizedBox(height: 14),
                      _buildHostProfileCard(),
                    ] else ...[
                      _buildPreviewCard(),
                      const SizedBox(height: 14),
                      _buildApplyCard(),
                    ],
                  ],
                )),
              ]),
            )),
    );
  }

  Widget _identityHeader() {
    final colors = Theme.of(context).colorScheme;
    final business = _businessNameCtrl.text.trim();
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        gradient: LinearGradient(colors: [colors.primary, colors.secondary]),
      ),
      padding: const EdgeInsets.all(18),
      child: Row(children: [
        CircleAvatar(backgroundColor: colors.surface, radius: 29,
          child: ProfileAvatarButton(name: ApiService.hostName, size: 44)),
        const SizedBox(width: 14),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(business.isEmpty ? ApiService.hostName : business,
            style: TextStyle(fontFamily: 'Ginata Serif', fontSize: 24, color: colors.onPrimary)),
          const SizedBox(height: 4),
          Text(_section == 0 ? 'Invoices & receipts' : ApiService.hostName,
            style: TextStyle(fontSize: 14, color: colors.onPrimary)),
        ])),
      ]),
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
            style: TextStyle(fontSize: 12, color: GinataColors.textSecondaryOf(context)),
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
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: GinataColors.surfaceOf(context),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: GinataColors.outlineVariant.withValues(alpha: 0.12)),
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
                  border: Border.all(color: GinataColors.surfaceContainerHighOf(context)),
                ),
                alignment: Alignment.center,
                child: _logoUrl.isEmpty
                    ? const Icon(Icons.storefront_outlined)
                    : Image.network(_logoUrl, fit: BoxFit.contain,
                        errorBuilder: (_, _, _) => const Icon(Icons.broken_image_outlined)),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _logoUrl.isEmpty ? 'Add your business logo' : 'Your business logo',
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
              await Navigator.of(context).push<void>(MaterialPageRoute(
                builder: (_) => const OrganizationSettingsScreen(openBranding: true),
              ));
              if (!mounted) return;
              try {
                final org = await ApiService.fetchOrganization();
                if (mounted) setState(() => _logoUrl = ApiService.mediaUrl(org?['logo_url']));
              } catch (_) {
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Could not check for a new logo.')),
                );
                }
              }
            },
          ),
        ],
      ),
    );
  }

  String? get _previewFontFamily {
    final f = _fontFamily.toLowerCase();
    if (f.contains('playfair') || f.contains('serif') || f.contains('times')) {
      return 'serif';
    }
    if (f.contains('courier') || f.contains('mono')) return 'monospace';
    return null;
  }

  Widget _buildPreviewCard() {
    final primary = _hexToColor(_primaryColor, GinataColors.primary);
    final secondary = _hexToColor(_secondaryColor, GinataColors.secondary);
    final business = _businessNameCtrl.text.trim().isEmpty
        ? 'Your Business Name'
        : _businessNameCtrl.text.trim();

    return _sectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(child: _sectionLabel('LIVE DOCUMENT PREVIEW')),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: primary.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  _layoutLabels[_layoutStyle] ?? 'Custom',
                  style: TextStyle(
                    fontSize: 9,
                    fontWeight: FontWeight.bold,
                    color: primary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            'Typography: ${_fontLabels[_fontFamily] ?? _fontFamily}',
            style: TextStyle(fontSize: 10, color: GinataColors.textMutedOf(context)),
          ),
          const SizedBox(height: 12),
          _buildPaperPreview(business, primary, secondary),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              OutlinedButton.icon(
                onPressed: _isPreviewing ? null : () => _previewPdf('invoice'),
                icon: const Icon(Icons.picture_as_pdf_outlined, size: 18),
                label: const Text('Preview invoice PDF'),
              ),
              OutlinedButton.icon(
                onPressed: _isPreviewing ? null : () => _previewPdf('receipt'),
                icon: const Icon(Icons.receipt_long_outlined, size: 18),
                label: const Text('Preview receipt PDF'),
              ),
            ],
          ),
          Text(
            'Sample figures only. The PDF preview shows the exact printed typography.',
            style: TextStyle(fontSize: 10, color: GinataColors.textMutedOf(context)),
          ),
        ],
      ),
    );
  }

  Widget _buildPaperPreview(String business, Color primary, Color secondary) {
    final ff = _previewFontFamily;
    TextStyle h(double size, {FontWeight w = FontWeight.bold, Color? c}) =>
        TextStyle(
          fontFamily: ff,
          fontSize: size,
          fontWeight: w,
          color: c ?? primary,
        );
    TextStyle b(
      double size, {
      Color? c,
      FontStyle s = FontStyle.normal,
      FontWeight w = FontWeight.normal,
    }) => TextStyle(
      fontFamily: ff,
      fontSize: size,
      color: c ?? GinataColors.textSecondaryOf(context),
      fontStyle: s,
      fontWeight: w,
    );

    Widget header;
    if (_layoutStyle == 'modern_corporate') {
      header = Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: primary,
          borderRadius: BorderRadius.circular(6),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Flexible(
              child: Text(
                business,
                style: h(12, c: Colors.white),
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const SizedBox(width: 8),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text('INVOICE', style: h(11, c: Colors.white)),
                Text('No: INV-0001', style: b(8, c: Colors.white70)),
              ],
            ),
          ],
        ),
      );
    } else if (_layoutStyle == 'classic_monograph') {
      header = Column(
        children: [
          Text(business, style: h(13), textAlign: TextAlign.center),
          const SizedBox(height: 2),
          Text(
            'INVOICE',
            style: b(10, c: secondary, w: FontWeight.bold),
          ),
          const SizedBox(height: 2),
          Text('No: INV-0001  ·  09 Nov 2026', style: b(8)),
          const SizedBox(height: 6),
          Container(height: 2, color: primary),
          const SizedBox(height: 2),
          Container(height: 0.7, color: secondary),
        ],
      );
    } else {
      header = Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Flexible(
                child: Text(
                  business,
                  style: h(12),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 8),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text('INVOICE', style: h(11)),
                  Text(
                    'No: INV-0001',
                    style: b(8, c: secondary, w: FontWeight.bold),
                  ),
                  Text('09 Nov 2026', style: b(8)),
                ],
              ),
            ],
          ),
          const SizedBox(height: 8),
          Divider(
            height: 1,
            thickness: 0.7,
            color: GinataColors.outlineVariantOf(context),
          ),
        ],
      );
    }

    final tableHeaderFilled = _layoutStyle != 'classic_monograph';

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: GinataColors.surfaceOf(context),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: GinataColors.outlineVariantOf(context)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          header,
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'ISSUED BY',
                      style: b(7.5, c: secondary, w: FontWeight.bold),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      business,
                      style: b(
                        8.5,
                        c: GinataColors.textPrimaryOf(context),
                        w: FontWeight.w600,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    Text('Nairobi, Kenya', style: b(8)),
                  ],
                ),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'BILLED TO',
                      style: b(7.5, c: secondary, w: FontWeight.bold),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Amina Kariuki',
                      style: b(
                        8.5,
                        c: GinataColors.textPrimaryOf(context),
                        w: FontWeight.w600,
                      ),
                    ),
                    Text(
                      'amina.k@example.com',
                      style: b(8),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          _buildItemsTable(primary, tableHeaderFilled, ff),
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('Balance Due', style: h(10)),
              Text('KES 103,000', style: h(11)),
            ],
          ),
          const SizedBox(height: 8),
          Container(height: 0.7, color: GinataColors.outlineVariantOf(context)),
          const SizedBox(height: 6),
          Text(
            _taxNotesCtrl.text.trim().isEmpty
                ? '0.00% VAT - Direct Rates'
                : _taxNotesCtrl.text.trim(),
            style: b(7.5, s: FontStyle.italic),
          ),
        ],
      ),
    );
  }

  Widget _buildItemsTable(Color primary, bool filled, String? ff) {
    final headTextColor = filled ? Colors.white : primary;
    return Container(
      decoration: BoxDecoration(
        border: Border.all(color: GinataColors.outlineVariantOf(context)),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
            decoration: BoxDecoration(
              color: filled ? primary : Colors.transparent,
              border: filled
                  ? null
                  : Border(
                      bottom: BorderSide(color: GinataColors.outlineVariantOf(context)),
                    ),
            ),
            child: Row(
              children: [
                Expanded(
                  flex: 5,
                  child: Text(
                    'Description',
                    style: TextStyle(
                      fontFamily: ff,
                      fontSize: 8.5,
                      fontWeight: FontWeight.bold,
                      color: headTextColor,
                    ),
                  ),
                ),
                Expanded(
                  flex: 1,
                  child: Text(
                    'Qty',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontFamily: ff,
                      fontSize: 8.5,
                      fontWeight: FontWeight.bold,
                      color: headTextColor,
                    ),
                  ),
                ),
                Expanded(
                  flex: 2,
                  child: Text(
                    'Total',
                    textAlign: TextAlign.right,
                    style: TextStyle(
                      fontFamily: ff,
                      fontSize: 8.5,
                      fontWeight: FontWeight.bold,
                      color: headTextColor,
                    ),
                  ),
                ),
              ],
            ),
          ),
          _previewRow('Accommodation · 4 nights', '4', 'KES 100,000', ff),
          _previewRow('Cleaning & turnover', '1', 'KES 4,000', ff, alt: true),
          _previewRow('Stay discount', '1', '-KES 1,000', ff),
        ],
      ),
    );
  }

  Widget _previewRow(
    String desc,
    String qty,
    String total,
    String? ff, {
    bool alt = false,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      color: alt ? GinataColors.surfaceSubduedOf(context) : Colors.white,
      child: Row(
        children: [
          Expanded(
            flex: 5,
            child: Text(
              desc,
              style: TextStyle(
                fontFamily: ff,
                fontSize: 8.5,
                color: GinataColors.textPrimaryOf(context),
              ),
              overflow: TextOverflow.ellipsis,
            ),
          ),
          Expanded(
            flex: 1,
            child: Text(
              qty,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: ff,
                fontSize: 8.5,
                color: GinataColors.textSecondaryOf(context),
              ),
            ),
          ),
          Expanded(
            flex: 2,
            child: Text(
              total,
              textAlign: TextAlign.right,
              style: TextStyle(
                fontFamily: ff,
                fontSize: 8.5,
                fontWeight: FontWeight.w600,
                color: GinataColors.textPrimaryOf(context),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHostProfileCard() {
    return _sectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(child: _sectionLabel('HOST PROFILE & BUSINESS DETAILS')),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: GinataColors.secondaryContainer,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  'KES PRIMARY',
                  style: TextStyle(
                    fontSize: 9,
                    fontWeight: FontWeight.bold,
                    color: GinataColors.primaryOf(context),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: _businessNameCtrl,
            decoration: const InputDecoration(
              labelText: 'Business name *',
            ),
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: _emailCtrl,
            decoration: const InputDecoration(
              labelText: 'Contact email *',
            ),
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: _phoneCtrl,
            decoration: const InputDecoration(
              labelText: 'Contact phone *',
            ),
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: _addressCtrl,
            decoration: const InputDecoration(
              labelText: 'Business address',
            ),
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
          DropdownButtonFormField<String>(
            isExpanded: true,
            key: ValueKey('layout-$_layoutStyle'),
            initialValue: _layoutStyle,
            decoration: const InputDecoration(labelText: 'Document Layout'),
            items: _layoutLabels.entries
                .map(
                  (e) => DropdownMenuItem(
                    value: e.key,
                    child: Text(e.value, style: const TextStyle(fontSize: 13)),
                  ),
                )
                .toList(),
            onChanged: (v) =>
                setState(() => _layoutStyle = v ?? 'minimalist_luxury'),
          ),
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
          const Text(
            'Brand Colors',
            style: TextStyle(fontWeight: FontWeight.w600, fontSize: 12),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: _colorPresets.map((preset) {
              final name = preset[0];
              final p = preset[1];
              final s = preset[2];
              final selected =
                  _primaryColor.toLowerCase() == p.toLowerCase() &&
                  _secondaryColor.toLowerCase() == s.toLowerCase();
              return InkWell(
                borderRadius: BorderRadius.circular(10),
                onTap: () => setState(() {
                  _primaryColor = p;
                  _secondaryColor = s;
                }),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: selected
                        ? GinataColors.secondaryContainer.withValues(alpha: 0.5)
                        : GinataColors.surfaceSubduedOf(context),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: selected
                          ? GinataColors.primary
                          : GinataColors.outlineVariantOf(context),
                      width: selected ? 1.5 : 1,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 14,
                        height: 14,
                        decoration: BoxDecoration(
                          color: _hexToColor(p, GinataColors.primary),
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 4),
                      Container(
                        width: 14,
                        height: 14,
                        decoration: BoxDecoration(
                          color: _hexToColor(s, GinataColors.secondary),
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        name,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: selected
                              ? FontWeight.bold
                              : FontWeight.normal,
                          color: GinataColors.textPrimaryOf(context),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }).toList(),
          ),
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
              hintText: '0.00% VAT - Direct Rates',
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
            style: TextStyle(fontSize: 12, color: GinataColors.textSecondaryOf(context)),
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
