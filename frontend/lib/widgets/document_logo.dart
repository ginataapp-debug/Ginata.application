import 'package:flutter/material.dart';

import '../services/api_service.dart';

/// Match the document generator: branding belongs to the current workspace,
/// even if the selected invoice snapshots an older supplier logo.
class DocumentLogo extends StatelessWidget {
  const DocumentLogo({
    super.key,
    required this.logoUrl,
    this.height = 64,
    this.centered = false,
  });

  final String? logoUrl;
  final double height;
  final bool centered;

  @override
  Widget build(BuildContext context) {
    final url = ApiService.mediaUrl(logoUrl?.trim());
    if (url.isEmpty) return const SizedBox.shrink();
    final alignment = centered ? Alignment.center : Alignment.centerLeft;
    return Align(
      widthFactor: 1,
      alignment: alignment,
      child: Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: height,
            maxWidth: height * 2.6,
          ),
          child: Image.network(
            url,
            key: ValueKey(url),
            height: height,
            fit: BoxFit.contain,
            alignment: alignment,
            semanticLabel: 'Business logo',
            errorBuilder: (context, error, trace) => const Tooltip(
              message:
                  'Could not load this logo. Check your connection or upload it again.',
              child: Icon(
                Icons.broken_image_outlined,
                semanticLabel: 'Business logo unavailable',
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Place the document reference below the identity on a narrow phone.
class DocumentHeading extends StatelessWidget {
  const DocumentHeading({
    super.key,
    required this.identity,
    required this.details,
    this.centered = false,
  });
  final Widget identity;
  final Widget details;
  final bool centered;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final compact =
          constraints.maxWidth < 420 ||
          MediaQuery.textScalerOf(context).scale(14) > 18;
      if (compact || centered) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            identity,
            const SizedBox(height: 12),
            Align(
              alignment: centered ? Alignment.center : Alignment.centerRight,
              child: details,
            ),
          ],
        );
      }
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: identity),
          const SizedBox(width: 12),
          Expanded(child: details),
        ],
      );
    },
  );
}
