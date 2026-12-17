import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import 'document_logo.dart';

const documentLayouts = {
  'minimalist_luxury': 'Minimalist Luxury',
  'classic_monograph': 'Classic Monograph',
  'modern_corporate': 'Modern Corporate',
};

String workspaceLayout(Map<String, dynamic> template) {
  final style = template['layout_style'];
  return documentLayouts.containsKey(style)
      ? style as String
      : 'minimalist_luxury';
}

Color documentInk(dynamic hex, Color fallback) {
  final value = int.tryParse(
    (hex ?? '').toString().replaceFirst('#', ''),
    radix: 16,
  );
  if (value == null) return fallback;
  final color = Color(0xff000000 | value);
  return 1.05 / (color.computeLuminance() + .05) >= 4.5 ? color : fallback;
}

String documentMoney(Map<String, dynamic> data, dynamic amount) {
  final value = num.tryParse('$amount');
  if (value == null || !value.isFinite) return '—';
  final currency = data['currency'] ?? 'KES';
  return NumberFormat.currency(
    locale: 'en',
    symbol: '$currency ',
    decimalDigits: value % 1 == 0 ? 0 : 2,
  ).format(value);
}

class LayoutSample extends StatelessWidget {
  const LayoutSample(this.style, this.ink, {super.key});
  final String style;
  final Color ink;

  @override
  Widget build(BuildContext context) {
    final classic = style == 'classic_monograph';
    final bold = style == 'modern_corporate';
    Widget line(double width, double height, Color color) =>
        Container(width: width, height: height, color: color);
    final shade = ink.withValues(alpha: .24);
    return Container(
      width: 34,
      height: 44,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: shade),
      ),
      child: Column(
        crossAxisAlignment: classic
            ? CrossAxisAlignment.center
            : CrossAxisAlignment.start,
        children: [
          if (bold)
            line(32, 11, ink)
          else
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 6, 4, 2),
              child: line(classic ? 17 : 10, 4, ink),
            ),
          Padding(
            padding: const EdgeInsets.all(4),
            child: Column(
              children: [
                line(24, classic ? 1 : 3, ink),
                for (var i = 0; i < 3; i++) ...[
                  const SizedBox(height: 3),
                  line(24, 1, shade),
                ],
                const SizedBox(height: 3),
                Align(
                  alignment: Alignment.centerRight,
                  child: line(11, bold ? 4 : 2, ink),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class DocumentStylePicker extends StatelessWidget {
  const DocumentStylePicker({
    super.key,
    required this.value,
    required this.template,
    required this.onChanged,
    this.allowDefault = true,
  });
  final String value;
  final Map<String, dynamic> template;
  final ValueChanged<String>? onChanged;
  final bool allowDefault;

  @override
  Widget build(BuildContext context) {
    final saved = workspaceLayout(template);
    final current = value.isEmpty ? saved : value;
    final ink = documentInk(template['primary_color'], const Color(0xff003329));
    final colors = Theme.of(context).colorScheme;
    Future<void> choose() async {
      final result = await showModalBottomSheet<String>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        showDragHandle: true,
        constraints: const BoxConstraints(maxWidth: 520),
        builder: (ctx) => SafeArea(
          top: false,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(8, 0, 8, 12),
                  child: Text(
                    'Document style',
                    style: Theme.of(ctx).textTheme.titleLarge,
                  ),
                ),
                for (final id in [
                  if (allowDefault) '',
                  ...documentLayouts.keys,
                ])
                  ListTile(
                    key: ValueKey('style-$id'),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                    selectedTileColor: colors.primary.withValues(alpha: .09),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    selected: value == id,
                    leading: id.isEmpty
                        ? const SizedBox(
                            width: 34,
                            child: Icon(Icons.business_outlined),
                          )
                        : LayoutSample(id, ink),
                    title: Text(
                      documentLayouts[id] ?? 'Workspace default',
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    subtitle: Text(switch (id) {
                      'classic_monograph' =>
                        'Centred type and fine double rules',
                      'modern_corporate' => 'Bold header and colour blocks',
                      'minimalist_luxury' => 'Open spacing and clean lines',
                      _ => 'Follows ${documentLayouts[saved]}',
                    }, style: const TextStyle(fontSize: 12)),
                    trailing: value == id
                        ? const Icon(Icons.check_circle_rounded)
                        : null,
                    onTap: () => Navigator.pop(ctx, id),
                  ),
                if (allowDefault)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(10, 12, 10, 0),
                    child: Text(
                      'Applies to this document. Set your default in Profile & brand.',
                      style: Theme.of(ctx).textTheme.bodySmall,
                    ),
                  ),
              ],
            ),
          ),
        ),
      );
      if (context.mounted && result != null) onChanged?.call(result);
    }

    return Semantics(
      button: true,
      label: 'Document style',
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onChanged == null ? null : choose,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
          child: Row(
            children: [
              LayoutSample(current, ink),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      value.isEmpty ? 'Workspace default' : 'Document style',
                      style: TextStyle(
                        fontSize: 11,
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                    Text(
                      documentLayouts[current] ?? 'Choose style',
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 14,
                        color: colors.onSurface,
                      ),
                    ),
                  ],
                ),
              ),
              const Icon(Icons.expand_more_rounded, size: 20),
            ],
          ),
        ),
      ),
    );
  }
}

/// A readable reflow of the selected document. The PDF button opens the actual
/// export, with its fixed page size and the server's print fonts.
class DocumentPaper extends StatelessWidget {
  const DocumentPaper({
    super.key,
    required this.data,
    required this.organization,
    required this.template,
    required this.layout,
    required this.receipt,
  });
  final Map<String, dynamic> data, organization, template;
  final bool receipt;
  final String layout;

  @override
  Widget build(BuildContext context) {
    final classic = layout == 'classic_monograph';
    final bold = layout == 'modern_corporate';
    final ink = documentInk(template['primary_color'], const Color(0xff003329));
    final accent = documentInk(
      template['secondary_color'],
      const Color(0xff466557),
    );
    final tint = Color.alphaBlend(ink.withValues(alpha: .065), Colors.white);
    final border = ink.withValues(alpha: .17);
    final font = (template['font_family'] ?? '').toString().toLowerCase();
    final family = font.contains('courier')
        ? 'monospace'
        : font.contains('playfair') || font.contains('times')
        ? 'Ginata Serif'
        : 'Roboto';
    final display = classic ? 'Ginata Serif' : family;
    String money(dynamic value) => documentMoney(data, value);
    String date(dynamic raw) {
      final parsed = DateTime.tryParse('$raw');
      return parsed == null ? '—' : DateFormat('d MMM yyyy').format(parsed);
    }

    String? content(dynamic value) {
      final s = value?.toString().trim();
      return s == null || s.isEmpty ? null : s;
    }

    final business =
        content(template['header_text']) ??
        content(data['supplier_name']) ??
        content(organization['name']) ??
        'Host';
    final logo = content(organization['logo_url']);
    final title = receipt
        ? 'Payment receipt'
        : switch (data['document_type']) {
            'quotation' => 'Quotation',
            'pro_forma' => 'Pro forma invoice',
            _ => 'Invoice',
          };
    final number = data[receipt ? 'receipt_number' : 'invoice_number'];
    final status = (data['status'] ?? '').toString().replaceAll('_', ' ');
    final primary = bold ? Colors.white : ink;
    final secondary = bold ? Colors.white : accent;
    final alignment = classic
        ? CrossAxisAlignment.center
        : CrossAxisAlignment.start;
    final textAlign = classic ? TextAlign.center : TextAlign.start;
    final lines = data['line_items'] as List? ?? const [];
    final notes = [
      if (!receipt) ...[
        content(
          template['payment_instructions'] ?? data['payment_instructions'],
        ),
        content(template['tax_notes']),
        content(data['payment_terms']),
        content(data['notes']),
      ],
      content(template['footer_text'] ?? data['footer']),
    ].whereType<String>().toList();
    Widget pair(String label, String value, {bool strong = false}) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            flex: 5,
            child: Text(label, style: TextStyle(color: accent)),
          ),
          const SizedBox(width: 8),
          Expanded(
            flex: 7,
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: TextStyle(
                color: ink,
                fontWeight: strong ? FontWeight.bold : FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
    Widget highlight(String label, String amount) => Container(
      padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 12),
      decoration: BoxDecoration(
        color: bold
            ? ink
            : classic
            ? Colors.transparent
            : tint,
        border: classic
            ? Border.symmetric(horizontal: BorderSide(color: ink))
            : null,
      ),
      child: Column(
        crossAxisAlignment: alignment,
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: secondary,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            amount,
            style: TextStyle(
              fontSize: 23,
              fontFamily: display,
              fontWeight: FontWeight.bold,
              color: primary,
            ),
          ),
        ],
      ),
    );
    Widget rule() => Column(
      children: [
        Divider(color: classic ? ink : border, height: 1),
        if (classic) ...[
          const SizedBox(height: 3),
          Divider(color: accent, height: 1),
        ],
      ],
    );
    return DecoratedBox(
      decoration: BoxDecoration(
        color: classic ? const Color(0xfffffcf6) : Colors.white,
        borderRadius: BorderRadius.circular(8),
        boxShadow: [
          BoxShadow(
            color: ink.withValues(alpha: .09),
            blurRadius: 16,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: DefaultTextStyle(
        style: TextStyle(
          color: const Color(0xff223730),
          fontSize: 13,
          height: 1.4,
          fontFamily: family,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
              decoration: BoxDecoration(
                color: bold ? ink : null,
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(8),
                ),
              ),
              child: DocumentHeading(
                centered: classic,
                identity: Column(
                  crossAxisAlignment: alignment,
                  children: [
                    if (logo != null && bold)
                      Align(
                        alignment: Alignment.centerLeft,
                        child: Container(
                          padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
                          margin: const EdgeInsets.only(bottom: 8),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: DocumentLogo(logoUrl: logo, height: 48),
                        ),
                      )
                    else
                      DocumentLogo(logoUrl: logo, centered: classic),
                    Text(
                      business,
                      textAlign: textAlign,
                      style: TextStyle(
                        fontSize: 18,
                        fontFamily: display,
                        color: primary,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
                details: Column(
                  crossAxisAlignment: classic
                      ? CrossAxisAlignment.center
                      : CrossAxisAlignment.end,
                  children: [
                    Text(
                      title,
                      textAlign: classic ? TextAlign.center : TextAlign.right,
                      style: TextStyle(
                        fontSize: 23,
                        fontFamily: display,
                        fontWeight: FontWeight.bold,
                        color: primary,
                      ),
                    ),
                    Text(
                      number?.toString() ?? '',
                      style: TextStyle(color: secondary, fontSize: 13),
                    ),
                    Text(
                      date(data[receipt ? 'receipt_date' : 'issue_date']),
                      style: TextStyle(color: secondary, fontSize: 12),
                    ),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 22),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (!bold) rule(),
                  const SizedBox(height: 18),
                  if (receipt) ...[
                    highlight(
                      'Amount received',
                      money(data['amount_received']),
                    ),
                    const SizedBox(height: 12),
                    pair(
                      'Received from',
                      data['issued_to_name'] ?? 'Guest',
                      strong: true,
                    ),
                    pair(
                      'Payment method',
                      (data['payment_method'] ?? '—')
                          .toString()
                          .replaceAll('_', ' ')
                          .toUpperCase(),
                    ),
                    if (content(data['transaction_reference'])
                        case final reference?)
                      pair('Reference', reference),
                    pair(
                      'Issued by',
                      content(data['issued_by_name']) ?? business,
                    ),
                    rule(),
                    pair(
                      'Balance due',
                      money(data['remaining_balance']),
                      strong: true,
                    ),
                  ] else ...[
                    Text(
                      'Billed to',
                      style: TextStyle(color: accent, fontSize: 12),
                    ),
                    Text(
                      data['billing_name'] ?? 'Guest',
                      style: TextStyle(
                        fontSize: 16,
                        color: ink,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    for (final field in [
                      'billing_company_name',
                      'billing_company_address',
                      'billing_email',
                      'billing_phone',
                    ])
                      if (content(data[field]) case final text?) Text(text),
                    const SizedBox(height: 6),
                    Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      spacing: 10,
                      runSpacing: 4,
                      children: [
                        if (data['due_date'] != null)
                          Text('Due ${date(data["due_date"])}'),
                        if (status.isNotEmpty)
                          Text(
                            '${status[0].toUpperCase()}${status.substring(1)}',
                            style: TextStyle(
                              color: accent,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 18),
                    if (lines.isNotEmpty)
                      LayoutBuilder(
                        builder: (context, constraints) {
                          final wide =
                              constraints.maxWidth >=
                              470 *
                                  MediaQuery.textScalerOf(context).scale(12) /
                                  12;
                          Widget line(
                            String name,
                            String qty,
                            String price,
                            String total, {
                            bool head = false,
                          }) {
                            final face = TextStyle(
                              fontWeight: FontWeight.w600,
                              color: head && !classic ? Colors.white : ink,
                            );
                            return Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 10,
                              ),
                              decoration: BoxDecoration(
                                color: head && !classic ? ink : null,
                                border: Border(
                                  bottom: BorderSide(color: border),
                                ),
                              ),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Expanded(
                                    flex: wide ? 5 : 6,
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(name, style: face),
                                        if (!wide && !head)
                                          Text(
                                            '$qty × $price',
                                            style: TextStyle(
                                              fontSize: 12,
                                              color: accent,
                                            ),
                                          ),
                                      ],
                                    ),
                                  ),
                                  if (wide) ...[
                                    Expanded(
                                      flex: 2,
                                      child: Text(
                                        qty,
                                        style: face,
                                        textAlign: TextAlign.center,
                                      ),
                                    ),
                                    Expanded(
                                      flex: 3,
                                      child: Text(
                                        price,
                                        style: face,
                                        textAlign: TextAlign.right,
                                      ),
                                    ),
                                  ],
                                  const SizedBox(width: 6),
                                  Expanded(
                                    flex: 4,
                                    child: Text(
                                      total,
                                      style: face,
                                      textAlign: TextAlign.right,
                                    ),
                                  ),
                                ],
                              ),
                            );
                          }

                          return Column(
                            children: [
                              line(
                                'Description',
                                'Qty',
                                'Unit price',
                                'Total',
                                head: true,
                              ),
                              for (final item in lines)
                                line(
                                  item['description'] ?? '',
                                  item['quantity']?.toString() ?? '1',
                                  money(item['unit_price']),
                                  money(item['total_amount']),
                                ),
                            ],
                          );
                        },
                      ),
                    const SizedBox(height: 10),
                    pair('Subtotal', money(data['subtotal'])),
                    pair('Taxes', money(data['tax_total'] ?? 0)),
                    if ((num.tryParse('${data["discount_total"]}') ?? 0) > 0)
                      pair('Discount', '−${money(data["discount_total"])}'),
                    pair(
                      'Grand total',
                      money(data['grand_total']),
                      strong: true,
                    ),
                    pair('Paid', money(data['amount_paid'] ?? 0)),
                    const SizedBox(height: 8),
                    highlight('Balance due', money(data['balance_due'])),
                  ],
                  if (notes.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    for (final note in notes)
                      Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Text(
                          note,
                          style: TextStyle(fontSize: 12, color: accent),
                        ),
                      ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
