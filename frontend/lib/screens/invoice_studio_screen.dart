import '../widgets/document_paper.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import 'organization_settings_screen.dart';
import '../services/workspace_updates.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../theme/ginata_theme.dart';
import '../services/api_service.dart';
import '../widgets/pdf_viewer.dart';

class InvoiceStudioScreen extends StatefulWidget {
  final String? initialReservationId;

  const InvoiceStudioScreen({super.key, this.initialReservationId});

  @override
  State<InvoiceStudioScreen> createState() => _InvoiceStudioScreenState();
}

class _InvoiceStudioScreenState extends State<InvoiceStudioScreen>
    with VisibleWorkspaceRead<InvoiceStudioScreen> {
  @override
  bool get readsOnTabChange => true;

  @override
  Future<void> readVisibleData() async {
    if (_isLoading || _isIssuing || _isExporting) return;
    await _loadData(quiet: true);
  }

  // Tab switcher: 'invoices' or 'receipts'
  String _activeTab = 'invoices';

  List<dynamic> _invoices = [];
  Map<String, dynamic>? _selectedInvoice;

  List<dynamic> _receipts = [];
  Map<String, dynamic>? _selectedReceipt;
  Map<String, dynamic>? _orgProfile;

  bool _isLoading = true;
  bool _loadFailed = false;
  int _loadVersion = 0;
  bool _isExporting = false;
  bool _isIssuing = false;

  // Selected template layout style
  Map<String, dynamic> _template = {};
  String _mobileView = 'list'; // 'list' or 'preview'

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData({bool quiet = false}) async {
    if (!quiet) setState(() => _isLoading = true);
    final version = ++_loadVersion;
    final List<dynamic> result;
    try {
      result = await Future.wait<dynamic>([
        ApiService.fetchInvoices(),
        ApiService.fetchReceipts(),
        ApiService.fetchOrganization(),
        ApiService.fetchTemplates(),
      ]);
    } on Exception {
      if (mounted && version == _loadVersion && !quiet) {
        setState(() {
          _isLoading = false;
          _loadFailed = true;
        });
      }
      return;
    }
    if (!mounted || version != _loadVersion) return;
    Map<String, dynamic>? select(
      List<dynamic> items,
      Map<String, dynamic>? previous,
    ) {
      if (items.isEmpty) return null;
      if (previous != null) {
        for (final item in items) {
          if (item['id'] == previous['id']) return item as Map<String, dynamic>;
        }
      }
      return items.first as Map<String, dynamic>;
    }

    setState(() {
      _loadFailed = false;
      _orgProfile = result[2];
      final templates = (result[3] as List).whereType<Map<String, dynamic>>();
      _template = templates.isEmpty
          ? {}
          : templates.firstWhere(
              (t) => t['is_default'] == true,
              orElse: () => templates.first,
            );
      _invoices = result[0];
      _receipts = result[1];
      _selectedInvoice = select(_invoices, _selectedInvoice);
      _selectedReceipt = select(_receipts, _selectedReceipt);
      _isLoading = false;
    });
  }

  Future<void> _export(String format) async {
    final record = _document;
    if (record == null || _busy) return;
    final receipt = _receipt;
    final style = _effective;
    setState(() => _isExporting = true);
    try {
      final doc = receipt
          ? await ApiService.exportReceipt(
              record['id'],
              format: format,
              layoutStyle: style,
            )
          : await ApiService.exportInvoice(
              record['id'],
              format,
              layoutStyle: format == 'csv' ? null : style,
            );
      if (!mounted) return;
      final fileName = doc['file_name']?.toString() ?? 'document.$format';
      final apiPath = '/documents/${doc["id"]}/download';
      if (format == 'pdf') {
        await openPdfViewer(
          context,
          title: documentLayouts[style]!,
          fileName: fileName,
          apiPath: apiPath,
        );
      } else {
        final bytes = await ApiService.downloadBytes(apiPath);
        if (mounted) {
          await saveDocumentToDevice(
            context,
            bytes: bytes,
            fileName: fileName,
            mimeType: format == 'csv'
                ? 'text/csv'
                : 'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
          );
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Could not export. $e')));
      }
    } finally {
      if (mounted) setState(() => _isExporting = false);
    }
  }

  void _issueInvoice() async {
    if (_selectedInvoice == null) return;
    setState(() => _isIssuing = true);

    try {
      final updated = await ApiService.issueInvoice(_selectedInvoice!['id']);
      if (!mounted) return;
      setState(() => _selectedInvoice = updated);
      _loadData(quiet: true);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Invoice issued successfully!'),
            backgroundColor: GinataColors.primary,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Issue error: $e')));
      }
    } finally {
      if (mounted) setState(() => _isIssuing = false);
    }
  }

  // --- EDIT INVOICE DIALOG ---
  void _openEditInvoiceDialog() {
    if (_selectedInvoice == null) return;
    final inv = _selectedInvoice!;

    String docType = inv['document_type'] ?? 'invoice';
    final nameCtrl = TextEditingController(text: inv['billing_name'] ?? '');
    final emailCtrl = TextEditingController(text: inv['billing_email'] ?? '');
    final phoneCtrl = TextEditingController(text: inv['billing_phone'] ?? '');
    final compNameCtrl = TextEditingController(
      text: inv['billing_company_name'] ?? '',
    );
    final compAddrCtrl = TextEditingController(
      text: inv['billing_company_address'] ?? '',
    );
    final termsCtrl = TextEditingController(text: inv['payment_terms'] ?? '');
    final notesCtrl = TextEditingController(text: inv['notes'] ?? '');
    DateTime dueDate =
        DateTime.tryParse(inv['due_date'].toString()) ??
        DateTime.now().add(const Duration(days: 7));

    // Editable line items list
    List<Map<String, dynamic>> items = [];
    final rawItems = inv['line_items'] as List<dynamic>?;
    if (rawItems != null && rawItems.isNotEmpty) {
      for (final it in rawItems) {
        items.add({
          'description': it['description'] ?? '',
          'quantity': it['quantity'] ?? 1,
          'unit_price': it['unit_price'] ?? 0,
          'tax_rate': it['tax_rate'] ?? 0.0,
          'discount_amount': it['discount_amount'] ?? 0,
        });
      }
    } else {
      items.add({
        'description': 'Accommodation Stay',
        'quantity': 1,
        'unit_price': inv['grand_total'] ?? 25000,
        'tax_rate': 0.0,
        'discount_amount': 0,
      });
    }

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (dialogCtx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          double calcTotal() {
            double total = 0;
            for (final it in items) {
              final qty = double.tryParse(it['quantity'].toString()) ?? 1;
              final price = double.tryParse(it['unit_price'].toString()) ?? 0;
              final disc =
                  double.tryParse(it['discount_amount'].toString()) ?? 0;
              final taxRate = double.tryParse(it['tax_rate'].toString()) ?? 0.0;
              final sub = (qty * price) - disc;
              total += sub + (sub * taxRate);
            }
            return total;
          }

          return Dialog(
            backgroundColor: GinataColors.surfaceOf(context),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 680, maxHeight: 760),
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'DOCUMENT STUDIO EDITOR',
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.bold,
                                letterSpacing: 1.2,
                                color: GinataColors.secondaryOf(context),
                              ),
                            ),
                            Text(
                              'Edit Invoice: ${inv['invoice_number']}',
                              style: TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.bold,
                                color: GinataColors.primaryOf(context),
                              ),
                            ),
                          ],
                        ),
                        IconButton(
                          icon: const Icon(Icons.close),
                          onPressed: () => Navigator.pop(dialogCtx),
                        ),
                      ],
                    ),
                    Divider(
                      height: 20,
                      color: GinataColors.surfaceContainerHighOf(context),
                    ),

                    Expanded(
                      child: ListView(
                        children: [
                          // Document type & Due Date
                          Row(
                            children: [
                              Expanded(
                                child: DropdownButtonFormField<String>(
                                  initialValue: docType,
                                  decoration: const InputDecoration(
                                    labelText: 'Document Type',
                                  ),
                                  items: const [
                                    DropdownMenuItem(
                                      value: 'invoice',
                                      child: Text('Invoice'),
                                    ),
                                    DropdownMenuItem(
                                      value: 'pro_forma',
                                      child: Text('Pro Forma Invoice'),
                                    ),
                                    DropdownMenuItem(
                                      value: 'quotation',
                                      child: Text('Price Quotation'),
                                    ),
                                  ],
                                  onChanged: (v) => setDialogState(
                                    () => docType = v ?? 'invoice',
                                  ),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: InkWell(
                                  onTap: () async {
                                    final picked = await showDatePicker(
                                      context: context,
                                      initialDate: dueDate,
                                      firstDate: DateTime.now().subtract(
                                        const Duration(days: 30),
                                      ),
                                      lastDate: DateTime.now().add(
                                        const Duration(days: 365),
                                      ),
                                    );
                                    if (picked != null) {
                                      setDialogState(() => dueDate = picked);
                                    }
                                  },
                                  child: InputDecorator(
                                    decoration: const InputDecoration(
                                      labelText: 'Due Date *',
                                    ),
                                    child: Text(
                                      DateFormat('yyyy-MM-dd').format(dueDate),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),

                          // Billing Contact
                          Text(
                            'Billing Contact (Guest)',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                              color: GinataColors.primaryOf(context),
                            ),
                          ),
                          const SizedBox(height: 6),
                          TextFormField(
                            controller: nameCtrl,
                            decoration: const InputDecoration(
                              labelText: 'Primary Guest / Billing Name *',
                            ),
                          ),
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              Expanded(
                                child: TextFormField(
                                  controller: emailCtrl,
                                  decoration: const InputDecoration(
                                    labelText: 'Billing Email',
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: TextFormField(
                                  controller: phoneCtrl,
                                  decoration: const InputDecoration(
                                    labelText: 'Billing Phone',
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),

                          // Company Billing
                          Text(
                            'Company Billing Identifiers (Optional)',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                              color: GinataColors.primaryOf(context),
                            ),
                          ),
                          const SizedBox(height: 6),
                          Row(
                            children: [
                              Expanded(
                                child: TextFormField(
                                  controller: compNameCtrl,
                                  decoration: const InputDecoration(
                                    labelText: 'Company / Employer Name',
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: TextFormField(
                                  controller: compAddrCtrl,
                                  decoration: const InputDecoration(
                                    labelText: 'Company Address',
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 16),

                          // Itemized Line Items Table
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                'Itemized Line Items',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.bold,
                                  color: GinataColors.primaryOf(context),
                                ),
                              ),
                              TextButton.icon(
                                icon: const Icon(Icons.add, size: 14),
                                label: const Text(
                                  'Add Item',
                                  style: TextStyle(fontSize: 11),
                                ),
                                onPressed: () {
                                  setDialogState(() {
                                    items.add({
                                      'description':
                                          'Additional Concierge / Stay Service',
                                      'quantity': 1,
                                      'unit_price': 5000,
                                      'tax_rate': 0.0,
                                      'discount_amount': 0,
                                    });
                                  });
                                },
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),

                          ...items.asMap().entries.map((entry) {
                            final idx = entry.key;
                            final it = entry.value;

                            return Container(
                              margin: const EdgeInsets.only(bottom: 8),
                              padding: const EdgeInsets.all(8),
                              decoration: BoxDecoration(
                                color: GinataColors.surfaceSubduedOf(context),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Column(
                                children: [
                                  TextFormField(
                                    initialValue: it['description']?.toString(),
                                    decoration: const InputDecoration(
                                      labelText: 'Description *',
                                      isDense: true,
                                    ),
                                    onChanged: (v) => it['description'] = v,
                                  ),
                                  const SizedBox(height: 6),
                                  Row(
                                    children: [
                                      SizedBox(
                                        width: 70,
                                        child: TextFormField(
                                          initialValue: it['quantity']
                                              ?.toString(),
                                          decoration: const InputDecoration(
                                            labelText: 'Qty',
                                            isDense: true,
                                          ),
                                          keyboardType: TextInputType.number,
                                          onChanged: (v) => setDialogState(
                                            () => it['quantity'] =
                                                double.tryParse(v) ?? 1,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: TextFormField(
                                          initialValue: it['unit_price']
                                              ?.toString(),
                                          decoration: const InputDecoration(
                                            labelText: 'Rate (KES)',
                                            isDense: true,
                                          ),
                                          keyboardType: TextInputType.number,
                                          onChanged: (v) => setDialogState(
                                            () => it['unit_price'] =
                                                double.tryParse(v) ?? 0,
                                          ),
                                        ),
                                      ),
                                      if (items.length > 1)
                                        IconButton(
                                          icon: const Icon(
                                            Icons.delete_outline,
                                            size: 18,
                                            color: GinataColors.alertTerracotta,
                                          ),
                                          onPressed: () {
                                            setDialogState(
                                              () => items.removeAt(idx),
                                            );
                                          },
                                        ),
                                    ],
                                  ),
                                ],
                              ),
                            );
                          }),

                          const SizedBox(height: 10),
                          Align(
                            alignment: Alignment.centerRight,
                            child: Text(
                              'Computed Grand Total: ${GinataFormatters.formatKES(calcTotal())}',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.bold,
                                color: GinataColors.primaryOf(context),
                              ),
                            ),
                          ),
                          const SizedBox(height: 12),

                          TextFormField(
                            controller: notesCtrl,
                            decoration: const InputDecoration(
                              labelText: 'Invoice Notes & Special Mentions',
                            ),
                            maxLines: 2,
                          ),
                          const SizedBox(height: 8),
                          TextFormField(
                            controller: termsCtrl,
                            decoration: const InputDecoration(
                              labelText: 'Payment Terms',
                            ),
                          ),
                        ],
                      ),
                    ),
                    Divider(
                      height: 20,
                      color: GinataColors.surfaceContainerHighOf(context),
                    ),

                    Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        OutlinedButton(
                          onPressed: () => Navigator.pop(dialogCtx),
                          child: const Text('Cancel'),
                        ),
                        const SizedBox(width: 10),
                        ElevatedButton(
                          onPressed: () async {
                            Navigator.pop(dialogCtx);
                            try {
                              final payload = {
                                'document_type': docType,
                                'due_date': DateFormat(
                                  'yyyy-MM-dd',
                                ).format(dueDate),
                                'billing_name': nameCtrl.text.trim(),
                                'billing_email':
                                    emailCtrl.text.trim().isNotEmpty
                                    ? emailCtrl.text.trim()
                                    : null,
                                'billing_phone':
                                    phoneCtrl.text.trim().isNotEmpty
                                    ? phoneCtrl.text.trim()
                                    : null,
                                'billing_company_name':
                                    compNameCtrl.text.trim().isNotEmpty
                                    ? compNameCtrl.text.trim()
                                    : null,
                                'billing_company_address':
                                    compAddrCtrl.text.trim().isNotEmpty
                                    ? compAddrCtrl.text.trim()
                                    : null,
                                'payment_terms':
                                    termsCtrl.text.trim().isNotEmpty
                                    ? termsCtrl.text.trim()
                                    : null,
                                'notes': notesCtrl.text.trim().isNotEmpty
                                    ? notesCtrl.text.trim()
                                    : null,
                                'line_items': items
                                    .map(
                                      (it) => {
                                        'description': it['description'],
                                        'quantity': it['quantity'],
                                        'unit_price': it['unit_price'],
                                        'tax_rate': it['tax_rate'] ?? 0.0,
                                        'discount_amount':
                                            it['discount_amount'] ?? 0,
                                      },
                                    )
                                    .toList(),
                                'force_edit': true,
                              };
                              final updated = await ApiService.updateInvoice(
                                inv['id'],
                                payload,
                              );
                              setState(() => _selectedInvoice = updated);
                              _loadData(quiet: true);
                              if (mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                    content: Text(
                                      'Invoice updated successfully!',
                                    ),
                                    backgroundColor: GinataColors.primary,
                                  ),
                                );
                              }
                            } catch (e) {
                              if (mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(content: Text('Update error: $e')),
                                );
                              }
                            }
                          },
                          child: const Text('Save Changes'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  // --- EDIT RECEIPT DIALOG ---
  void _openEditReceiptDialog() {
    if (_selectedReceipt == null) return;
    final rec = _selectedReceipt!;

    final toNameCtrl = TextEditingController(text: rec['issued_to_name'] ?? '');
    final byNameCtrl = TextEditingController(
      text: rec['issued_by_name'] ?? 'Host',
    );
    final txRefCtrl = TextEditingController(
      text: rec['transaction_reference'] ?? '',
    );
    final amountCtrl = TextEditingController(
      text: rec['amount_received']?.toString() ?? '0',
    );
    final balanceCtrl = TextEditingController(
      text: rec['remaining_balance']?.toString() ?? '0',
    );
    String method = rec['payment_method'] ?? 'mpesa';
    DateTime recDate =
        DateTime.tryParse(rec['receipt_date'].toString()) ?? DateTime.now();

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (dialogCtx) => StatefulBuilder(
        builder: (ctx, setDialogState) => Dialog(
          backgroundColor: GinataColors.surfaceOf(context),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 540, maxHeight: 620),
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'OFFICIAL PAYMENT RECEIPT EDITOR',
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                              letterSpacing: 1.2,
                              color: GinataColors.secondaryOf(context),
                            ),
                          ),
                          Text(
                            'Edit Receipt: ${rec['receipt_number']}',
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                              color: GinataColors.primaryOf(context),
                            ),
                          ),
                        ],
                      ),
                      IconButton(
                        icon: const Icon(Icons.close),
                        onPressed: () => Navigator.pop(dialogCtx),
                      ),
                    ],
                  ),
                  Divider(
                    height: 20,
                    color: GinataColors.surfaceContainerHighOf(context),
                  ),

                  Expanded(
                    child: ListView(
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: InkWell(
                                onTap: () async {
                                  final picked = await showDatePicker(
                                    context: context,
                                    initialDate: recDate,
                                    firstDate: DateTime.now().subtract(
                                      const Duration(days: 365),
                                    ),
                                    lastDate: DateTime.now().add(
                                      const Duration(days: 30),
                                    ),
                                  );
                                  if (picked != null) {
                                    setDialogState(() => recDate = picked);
                                  }
                                },
                                child: InputDecorator(
                                  decoration: const InputDecoration(
                                    labelText: 'Payment Date *',
                                  ),
                                  child: Text(
                                    DateFormat('yyyy-MM-dd').format(recDate),
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: DropdownButtonFormField<String>(
                                initialValue: method,
                                decoration: const InputDecoration(
                                  labelText: 'Payment Method',
                                ),
                                items: const [
                                  DropdownMenuItem(
                                    value: 'mpesa',
                                    child: Text('M-Pesa'),
                                  ),
                                  DropdownMenuItem(
                                    value: 'card',
                                    child: Text('Credit / Debit Card'),
                                  ),
                                  DropdownMenuItem(
                                    value: 'bank_transfer',
                                    child: Text('Bank Transfer'),
                                  ),
                                  DropdownMenuItem(
                                    value: 'cash',
                                    child: Text('Cash'),
                                  ),
                                ],
                                onChanged: (v) =>
                                    setDialogState(() => method = v ?? 'mpesa'),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        TextFormField(
                          controller: txRefCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Transaction / M-Pesa Code',
                            hintText: 'e.g. QK8912KLM',
                          ),
                        ),
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            Expanded(
                              child: TextFormField(
                                controller: amountCtrl,
                                decoration: const InputDecoration(
                                  labelText: 'Amount Received (KES) *',
                                ),
                                keyboardType: TextInputType.number,
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: TextFormField(
                                controller: balanceCtrl,
                                decoration: const InputDecoration(
                                  labelText: 'Remaining Balance (KES)',
                                ),
                                keyboardType: TextInputType.number,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        TextFormField(
                          controller: toNameCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Issued To (Guest Name) *',
                          ),
                        ),
                        const SizedBox(height: 12),
                        TextFormField(
                          controller: byNameCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Issued By (Host Name) *',
                          ),
                        ),
                      ],
                    ),
                  ),
                  Divider(
                    height: 20,
                    color: GinataColors.surfaceContainerHighOf(context),
                  ),

                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      OutlinedButton(
                        onPressed: () => Navigator.pop(dialogCtx),
                        child: const Text('Cancel'),
                      ),
                      const SizedBox(width: 10),
                      ElevatedButton(
                        onPressed: () async {
                          Navigator.pop(dialogCtx);
                          try {
                            final payload = {
                              'receipt_date': DateFormat(
                                'yyyy-MM-dd',
                              ).format(recDate),
                              'payment_method': method,
                              'transaction_reference':
                                  txRefCtrl.text.trim().isNotEmpty
                                  ? txRefCtrl.text.trim()
                                  : null,
                              'amount_received':
                                  double.tryParse(amountCtrl.text) ?? 0,
                              'remaining_balance':
                                  double.tryParse(balanceCtrl.text) ?? 0,
                              'issued_to_name': toNameCtrl.text.trim(),
                              'issued_by_name': byNameCtrl.text.trim(),
                            };
                            final updated = await ApiService.updateReceipt(
                              rec['id'].toString(),
                              payload,
                            );
                            setState(() => _selectedReceipt = updated);
                            _loadData(quiet: true);
                            if (mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text(
                                    'Receipt updated successfully!',
                                  ),
                                  backgroundColor: GinataColors.primary,
                                ),
                              );
                            }
                          } catch (e) {
                            if (mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(content: Text('Update error: $e')),
                              );
                            }
                          }
                        },
                        child: const Text('Save Receipt'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _openSendDialog() async {
    final invoice = _selectedInvoice;
    if (invoice == null || _busy) return;
    final style = _effective;
    var email = (invoice['billing_email'] ?? '').toString();
    final form = GlobalKey<FormState>();
    final channel = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        scrollable: true,
        title: const Text('Send invoice'),
        content: Form(
          key: form,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('${invoice["invoice_number"]} · ${documentLayouts[style]}'),
              const SizedBox(height: 16),
              TextFormField(
                initialValue: email,
                keyboardType: TextInputType.emailAddress,
                decoration: const InputDecoration(labelText: 'Guest email'),
                onChanged: (value) => email = value.trim(),
                validator: (value) =>
                    RegExp(
                      r'^[^@\s]+@[^@\s]+\.[^@\s]+$',
                    ).hasMatch(value?.trim() ?? '')
                    ? null
                    : 'Enter a valid email address.',
              ),
              const SizedBox(height: 12),
              const Text('Your guest gets a private link to the PDF.'),
              TextButton.icon(
                onPressed: () => Navigator.pop(ctx, 'whatsapp'),
                icon: const Icon(Icons.chat_outlined),
                label: const Text('Open in WhatsApp'),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              if (form.currentState!.validate()) Navigator.pop(ctx, 'email');
            },
            child: const Text('Send email'),
          ),
        ],
      ),
    );
    if (channel == null || !mounted) return;
    if (channel == 'whatsapp') {
      await _copyLink(whatsapp: true);
      return;
    }
    setState(() => _isExporting = true);
    try {
      final result = await ApiService.sendInvoice(
        invoice['id'],
        'email',
        email.trim(),
        layoutStyle: style,
      );
      if (!mounted) return;
      final ok = ['sent', 'delivered'].contains(result['status']);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            ok
                ? 'Email sent to $email.'
                : result['error_message'] ??
                      'Delivery failed. Try copying the PDF link.',
          ),
        ),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Could not send invoice. $e')));
      }
    } finally {
      if (mounted) setState(() => _isExporting = false);
    }
  }

  void _openCreateInvoiceDialog() async {
    final resList = await ApiService.fetchReservations();
    if (!mounted) return;

    String? selectedResId = resList.isNotEmpty
        ? resList.first['id'].toString()
        : null;
    String docType = 'invoice';
    final guestNameCtrl = TextEditingController(text: 'Valued Guest');
    final propNameCtrl = TextEditingController(text: 'Residence Suite');
    final nightsCtrl = TextEditingController(text: '3');
    final rateCtrl = TextEditingController(text: '15000');
    bool isCustom = resList.isEmpty;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (dialogCtx, setDialogState) => AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          title: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: GinataColors.secondaryContainer.withValues(alpha: 0.4),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(
                  Icons.note_add_outlined,
                  color: GinataColors.primaryOf(context),
                  size: 20,
                ),
              ),
              const SizedBox(width: 10),
              const Expanded(
                child: Text(
                  'Generate Document',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                ),
              ),
            ],
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                DropdownButtonFormField<String>(
                  initialValue: docType,
                  decoration: const InputDecoration(labelText: 'Document Type'),
                  items: const [
                    DropdownMenuItem(value: 'invoice', child: Text('Invoice')),
                    DropdownMenuItem(
                      value: 'pro_forma',
                      child: Text('Pro Forma Invoice'),
                    ),
                    DropdownMenuItem(
                      value: 'quotation',
                      child: Text('Price Quotation'),
                    ),
                  ],
                  onChanged: (v) =>
                      setDialogState(() => docType = v ?? 'invoice'),
                ),
                const SizedBox(height: 12),
                if (resList.isNotEmpty) ...[
                  Row(
                    children: [
                      Expanded(
                        child: ChoiceChip(
                          label: const Text('From Existing Stay'),
                          selected: !isCustom,
                          onSelected: (val) =>
                              setDialogState(() => isCustom = !val),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: ChoiceChip(
                          label: const Text('Custom Direct Bill'),
                          selected: isCustom,
                          onSelected: (val) =>
                              setDialogState(() => isCustom = val),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                ],
                if (!isCustom && resList.isNotEmpty) ...[
                  DropdownButtonFormField<String>(
                    initialValue: selectedResId,
                    decoration: const InputDecoration(
                      labelText: 'Select Stay *',
                    ),
                    isExpanded: true,
                    items: resList.map<DropdownMenuItem<String>>((r) {
                      final guest = r['primary_guest'] ?? {};
                      final name =
                          '${guest['first_name'] ?? ''} ${guest['last_name'] ?? ''}'
                              .trim();
                      final prop = r['property']?['name'] ?? 'Residence';
                      return DropdownMenuItem(
                        value: r['id'].toString(),
                        child: Text(
                          '${name.isNotEmpty ? name : "Guest"} ($prop)',
                          overflow: TextOverflow.ellipsis,
                        ),
                      );
                    }).toList(),
                    onChanged: (v) => setDialogState(() => selectedResId = v),
                  ),
                ] else ...[
                  TextField(
                    controller: guestNameCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Guest / Client Name *',
                      hintText: 'e.g. Amina Kariuki',
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: propNameCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Estate / Property *',
                      hintText: 'e.g. Primary Residence',
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: nightsCtrl,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                            labelText: 'Nights *',
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        flex: 2,
                        child: TextField(
                          controller: rateCtrl,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                            labelText: 'Nightly Rate (KES) *',
                            prefixText: 'KES ',
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogCtx),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: GinataColors.primary,
                foregroundColor: Colors.white,
              ),
              onPressed: () async {
                Navigator.pop(dialogCtx);
                try {
                  String targetResId = selectedResId ?? '';
                  if (isCustom || targetResId.isEmpty) {
                    final n = int.tryParse(nightsCtrl.text) ?? 1;
                    final r = double.tryParse(rateCtrl.text) ?? 15000;
                    final props = await ApiService.fetchProperties();
                    String propId;
                    if (props.isNotEmpty) {
                      propId = props.first['id'].toString();
                    } else {
                      final newProp = await ApiService.createProperty({
                        'name': propNameCtrl.text.trim().isNotEmpty
                            ? propNameCtrl.text.trim()
                            : 'Primary Estate',
                        'city': 'Nairobi',
                        'country': 'Kenya',
                        'base_rate_night': r,
                      });
                      propId = newProp['id'].toString();
                    }
                    final now = DateTime.now();
                    final checkInStr = DateFormat('yyyy-MM-dd').format(now);
                    final checkOutStr = DateFormat(
                      'yyyy-MM-dd',
                    ).format(now.add(Duration(days: n)));

                    final directRes = await ApiService.createReservation({
                      'property_id': propId,
                      'guest_first_name': guestNameCtrl.text.trim().isNotEmpty
                          ? guestNameCtrl.text.trim()
                          : 'Valued Guest',
                      'guest_last_name': '',
                      'check_in_date': checkInStr,
                      'check_out_date': checkOutStr,
                      'number_of_nights': n,
                      'nightly_rate': r,
                      'booking_source': 'direct',
                    });
                    targetResId = directRes['id'].toString();
                  }

                  final newInv = await ApiService.createInvoice(targetResId, {
                    'document_type': docType,
                  });
                  if (!mounted) return;
                  setState(() {
                    _activeTab = 'invoices';
                    _selectedInvoice = newInv;
                    _mobileView = 'preview';
                  });
                  _loadData(quiet: true);
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text('Created ${newInv['invoice_number']}!'),
                      backgroundColor: GinataColors.primary,
                    ),
                  );
                } catch (e) {
                  if (mounted) {
                    ScaffoldMessenger.of(
                      context,
                    ).showSnackBar(SnackBar(content: Text('Error: $e')));
                  }
                }
              },
              child: const Text('Generate Document'),
            ),
          ],
        ),
      ),
    );
  }

  bool get _receipt => _activeTab == 'receipts';
  Map<String, dynamic>? get _document =>
      _receipt ? _selectedReceipt : _selectedInvoice;
  final Map<String, String> _overrides = {};
  String get _selectionKey => '$_activeTab/${_document?["id"]}';
  String get _choice => _overrides[_selectionKey] ?? '';
  String get _effective =>
      _choice.isEmpty ? workspaceLayout(_template) : _choice;
  bool get _busy => _isExporting || _isIssuing;

  Future<void> _openBranding() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => const OrganizationSettingsScreen(openBranding: true),
      ),
    );
    if (mounted) await _loadData(quiet: true);
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) =>
        _buildStudio(context, constraints.maxWidth >= 720),
  );

  Widget _buildStudio(BuildContext context, bool wide) {
    final preview = !wide && _mobileView == 'preview';
    final colors = Theme.of(context).colorScheme;
    return PopScope(
      canPop: !preview,
      onPopInvokedWithResult: (popped, _) {
        if (!popped && preview) setState(() => _mobileView = 'list');
      },
      child: Scaffold(
        appBar: AppBar(
          titleSpacing: preview ? 0 : 16,
          leading: preview
              ? IconButton(
                  tooltip: 'Documents',
                  icon: const Icon(Icons.arrow_back_rounded),
                  onPressed: () => setState(() => _mobileView = 'list'),
                )
              : null,
          title: Text(
            preview
                ? (_receipt ? 'Receipt' : 'Invoice')
                : 'Invoices & Receipts',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),
          actions: [
            IconButton(
              tooltip: 'Business logo',
              icon: const Icon(Icons.add_photo_alternate_outlined),
              onPressed: _busy ? null : _openBranding,
            ),
            if (preview && _document != null)
              _actions()
            else
              IconButton(
                tooltip: 'New Document',
                icon: const Icon(Icons.add_rounded),
                onPressed: _busy ? null : _openCreateInvoiceDialog,
              ),
            const SizedBox(width: 6),
          ],
        ),
        body: _isLoading
            ? const Center(child: CircularProgressIndicator())
            : _loadFailed
            ? Center(
                child: ListView(
                  shrinkWrap: true,
                  padding: const EdgeInsets.all(24),
                  children: [
                    const Text(
                      'Could not load your documents. Check your connection.',
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 16),
                    Center(
                      child: FilledButton(
                        onPressed: _loadData,
                        child: const Text('Try again'),
                      ),
                    ),
                  ],
                ),
              )
            : LayoutBuilder(
                builder: (context, constraints) {
                  if (!wide) return preview ? _detail(false) : _list(false);
                  return Row(
                    children: [
                      SizedBox(
                        width: (constraints.maxWidth * .32)
                            .clamp(265, 350)
                            .toDouble(),
                        child: _list(true),
                      ),
                      VerticalDivider(width: 1, color: colors.outlineVariant),
                      Expanded(child: _detail(true)),
                    ],
                  );
                },
              ),
      ),
    );
  }

  Widget _list(bool wide) {
    final colors = Theme.of(context).colorScheme;
    final items = _receipt ? _receipts : _invoices;
    return Material(
      color: colors.surface,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
            child: SizedBox(
              width: double.infinity,
              child: SegmentedButton<String>(
                showSelectedIcon: false,
                selected: {_activeTab},
                segments: [
                  ButtonSegment(
                    value: 'invoices',
                    label: Text(
                      'Invoices (${_invoices.length})',
                      textAlign: TextAlign.center,
                    ),
                  ),
                  ButtonSegment(
                    value: 'receipts',
                    label: Text(
                      'Receipts (${_receipts.length})',
                      textAlign: TextAlign.center,
                    ),
                  ),
                ],
                onSelectionChanged: _busy
                    ? null
                    : (v) => setState(() => _activeTab = v.single),
              ),
            ),
          ),
          Expanded(
            child: items.isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(
                        _receipt
                            ? 'Receipts appear here when you record a payment.'
                            : 'Create your first invoice with the + button.',
                        textAlign: TextAlign.center,
                      ),
                    ),
                  )
                : ListView.separated(
                    key: PageStorageKey(_activeTab),
                    padding: const EdgeInsets.fromLTRB(10, 0, 10, 28),
                    itemCount: items.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 4),
                    itemBuilder: (context, i) {
                      final record = items[i] as Map<String, dynamic>;
                      final selected = wide && _document?['id'] == record['id'];
                      final name =
                          record[_receipt
                              ? 'issued_to_name'
                              : 'billing_name'] ??
                          'Guest';
                      final amount = documentMoney(
                        record,
                        record[_receipt ? 'amount_received' : 'grand_total'],
                      );
                      final reference =
                          record[_receipt
                              ? 'receipt_number'
                              : 'invoice_number'] ??
                          '';
                      final status =
                          (_receipt ? record['receipt_date'] : record['status'])
                              ?.toString()
                              .replaceAll('_', ' ') ??
                          '';
                      return Material(
                        color: selected
                            ? colors.primary.withValues(alpha: .1)
                            : colors.surface,
                        borderRadius: BorderRadius.circular(14),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(14),
                          onTap: _busy
                              ? null
                              : () => setState(() {
                                  if (_receipt) {
                                    _selectedReceipt = record;
                                  } else {
                                    _selectedInvoice = record;
                                  }
                                  _mobileView = 'preview';
                                }),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 13,
                              vertical: 15,
                            ),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        name,
                                        style: TextStyle(
                                          fontWeight: FontWeight.w700,
                                          color: colors.onSurface,
                                          fontSize: 15,
                                        ),
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        reference,
                                        style: TextStyle(
                                          fontSize: 12,
                                          color: colors.onSurfaceVariant,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Flexible(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.end,
                                    children: [
                                      Text(
                                        amount,
                                        style: TextStyle(
                                          fontWeight: FontWeight.bold,
                                          color: colors.primary,
                                          fontSize: 14,
                                        ),
                                        textAlign: TextAlign.end,
                                      ),
                                      if (status.isNotEmpty)
                                        Text(
                                          '${status[0].toUpperCase()}${status.substring(1)}',
                                          style: TextStyle(
                                            fontSize: 12,
                                            color: colors.onSurfaceVariant,
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  Future<void> _copyLink({bool whatsapp = false}) async {
    final doc = _document;
    if (doc == null || _busy) return;
    setState(() => _isExporting = true);
    try {
      final result = _receipt
          ? await ApiService.exportReceipt(doc['id'], layoutStyle: _effective)
          : await ApiService.exportInvoice(
              doc['id'],
              'pdf',
              layoutStyle: _effective,
            );
      final token = result['secure_token']?.toString();
      if (token == null || token.isEmpty) {
        throw Exception('No sharing link returned.');
      }
      if (!mounted) return;
      final link = '${ApiService.baseUrl}/public/documents/$token/download';
      if (whatsapp) {
        final digits = (doc['billing_phone'] ?? '').toString().replaceAll(
          RegExp(r'[^0-9]'),
          '',
        );
        final phone = digits.startsWith('0') ? '' : digits;
        final uri = Uri.https('wa.me', '/$phone', {
          'text': 'Your invoice ${doc["invoice_number"]} is ready. $link',
        });
        if (await launchUrl(uri, mode: LaunchMode.externalApplication)) return;
      }
      await Clipboard.setData(ClipboardData(text: link));
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('PDF link copied. Share it only with your guest.'),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Could not copy link. $e')));
      }
    } finally {
      if (mounted) setState(() => _isExporting = false);
    }
  }

  Widget _actions() {
    final actions = <(String, IconData, VoidCallback)>[
      (
        _receipt ? 'Edit receipt' : 'Edit invoice',
        Icons.edit_outlined,
        _receipt ? _openEditReceiptDialog : _openEditInvoiceDialog,
      ),
      if (!_receipt && _selectedInvoice?['status'] == 'draft')
        ('Issue invoice', Icons.check_circle_outline, _issueInvoice),
      if (!_receipt) ('Send to guest', Icons.send_outlined, _openSendDialog),
      ('Copy PDF link', Icons.link_rounded, _copyLink),
      ('Download Word', Icons.description_outlined, () => _export('docx')),
      if (!_receipt)
        ('Download CSV', Icons.table_chart_outlined, () => _export('csv')),
    ];
    return PopupMenuButton<int>(
      enabled: !_busy,
      tooltip: 'Document actions',
      icon: const Icon(Icons.more_horiz_rounded),
      onSelected: (index) => actions[index].$3(),
      itemBuilder: (context) => [
        for (final (index, action) in actions.indexed)
          PopupMenuItem(
            value: index,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(action.$2, size: 20),
                const SizedBox(width: 12),
                Flexible(child: Text(action.$1)),
              ],
            ),
          ),
      ],
    );
  }

  Widget _detail(bool wide) {
    final doc = _document;
    if (doc == null) {
      return const Center(child: Text('Choose a document to preview.'));
    }
    final colors = Theme.of(context).colorScheme;
    return Column(
      children: [
        Material(
          color: colors.surface,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
            child: Row(
              children: [
                Expanded(
                  child: DocumentStylePicker(
                    value: _choice,
                    template: _template,
                    onChanged: _busy
                        ? null
                        : (style) => setState(() {
                            if (style.isEmpty) {
                              _overrides.remove(_selectionKey);
                            } else {
                              _overrides[_selectionKey] = style;
                            }
                          }),
                  ),
                ),
                const SizedBox(width: 6),
                FilledButton.icon(
                  onPressed: _busy ? null : () => _export('pdf'),
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(0, 46),
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                  ),
                  icon: _isExporting
                      ? const SizedBox.square(
                          dimension: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.picture_as_pdf_outlined, size: 18),
                  label: Text(
                    MediaQuery.textScalerOf(context).scale(14) > 17 ||
                            MediaQuery.sizeOf(context).width < 352
                        ? 'PDF'
                        : 'View PDF',
                  ),
                ),
                if (wide) _actions(),
              ],
            ),
          ),
        ),
        if (_isIssuing) const LinearProgressIndicator(),
        Expanded(
          child: SingleChildScrollView(
            key: PageStorageKey('paper-$_selectionKey'),
            padding: EdgeInsets.fromLTRB(
              wide ? 24 : 12,
              16,
              wide ? 24 : 12,
              28,
            ),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 690),
                child: DocumentPaper(
                  data: doc,
                  organization: _orgProfile ?? const {},
                  template: _template,
                  layout: _effective,
                  receipt: _receipt,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
