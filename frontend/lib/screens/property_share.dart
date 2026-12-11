import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:share_plus/share_plus.dart';

import '../services/api_service.dart';
import '../theme/ginata_theme.dart';
import '../widgets/pdf_viewer.dart' show saveDocumentToDevice;
import 'property_utils.dart';

Future<XFile?> _loadCover(String url) async {
  const maximumBytes = 10 * 1024 * 1024;
  final uri = Uri.tryParse(url);
  if (uri == null ||
      !['http', 'https'].contains(uri.scheme) ||
      !uri.hasAuthority ||
      uri.userInfo.isNotEmpty) {
    return null;
  }

  try {
    return await (() async {
      final response = await ApiService.client.send(http.Request('GET', uri));
      final mime = response.headers['content-type']?.split(';').first.trim();
      final extension = switch (mime) {
        'image/jpeg' => 'jpg',
        'image/png' => 'png',
        'image/webp' => 'webp',
        _ => null,
      };
      if (response.statusCode != 200 ||
          extension == null ||
          (response.contentLength ?? 0) > maximumBytes) {
        await response.stream.listen((_) {}).cancel();
        return null;
      }

      final cover = BytesBuilder(copy: false);
      await for (final part in response.stream) {
        if (cover.length + part.length > maximumBytes) return null;
        cover.add(part);
      }
      if (cover.isEmpty) return null;
      return XFile.fromData(
        cover.takeBytes(),
        mimeType: mime,
        name: 'ginata-cover.$extension',
      );
    })().timeout(const Duration(seconds: 12));
  } catch (_) {
    return null;
  }
}

Future<void> showPropertyShare(
  BuildContext context,
  Map<String, dynamic> property,
) {
  final name = propertyText(property['name']).trim().ifEmpty('Property');
  final location = [
    propertyText(property['city']).trim(),
    propertyText(property['country']).trim(),
  ].where((part) => part.isNotEmpty).join(', ');
  final rate = GinataFormatters.formatKES(property['default_nightly_rate']);
  final cleaning = GinataFormatters.formatKES(property['cleaning_fee']);
  final details = [
    '🏡 $name',
    if (location.isNotEmpty) location,
    '',
    'Nightly rate: $rate',
    'Cleaning fee: $cleaning',
    '',
    'Contact the host for availability and booking.',
  ].join('\n');
  final coverUrl = propertyGallery(property).firstOrNull;
  final cover = coverUrl == null
      ? Future<XFile?>.value(null)
      : _loadCover(coverUrl);

  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (sheetContext) => SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 22),
        child: FutureBuilder<XFile?>(
          future: cover,
          builder: (context, snapshot) {
            final photo = snapshot.data;
            final available = snapshot.connectionState == ConnectionState.done;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Share listing',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 12),
                if (coverUrl != null) ...[
                  ClipRRect(
                    borderRadius: BorderRadius.circular(14),
                    child: AspectRatio(
                      aspectRatio: 2.4,
                      child: Image.network(
                        coverUrl,
                        fit: BoxFit.cover,
                        semanticLabel: 'Cover photo of $name',
                        errorBuilder: (_, _, _) => const Center(
                          child: Icon(Icons.image_not_supported_outlined),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
                Text(details, style: Theme.of(context).textTheme.bodyMedium),
                if (available && coverUrl != null && photo == null) ...[
                  const SizedBox(height: 8),
                  const Text(
                    'The cover could not be attached. You can still share the listing details.',
                  ),
                ],
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    Builder(
                      builder: (buttonContext) => FilledButton.icon(
                        icon: const Icon(Icons.ios_share),
                        label: Text(
                          available
                              ? (photo == null
                                    ? 'Share details'
                                    : 'Share with photo')
                              : 'Preparing photo',
                        ),
                        onPressed: !available
                            ? null
                            : () async {
                                final messenger = ScaffoldMessenger.of(
                                  buttonContext,
                                );
                                final box =
                                    buttonContext.findRenderObject()
                                        as RenderBox;
                                try {
                                  final result = await SharePlus.instance.share(
                                    ShareParams(
                                      text: details,
                                      files: photo == null ? null : [photo],
                                      fileNameOverrides: photo == null
                                          ? null
                                          : [photo.name],
                                      downloadFallbackEnabled: false,
                                      sharePositionOrigin:
                                          box.localToGlobal(Offset.zero) &
                                          box.size,
                                    ),
                                  );
                                  if (result.status !=
                                      ShareResultStatus.unavailable) {
                                    return;
                                  }
                                } catch (_) {
                                  // Provide the same fallback for share targets unavailable on this device.
                                }
                                if (!messenger.mounted) return;
                                messenger.showSnackBar(
                                  const SnackBar(
                                    content: Text(
                                      'Use Copy details and Save photo to share from this device.',
                                    ),
                                  ),
                                );
                              },
                      ),
                    ),
                    TextButton(
                      onPressed: () async {
                        final messenger = ScaffoldMessenger.of(context);
                        await Clipboard.setData(ClipboardData(text: details));
                        if (!messenger.mounted) return;
                        messenger.showSnackBar(
                          const SnackBar(
                            content: Text('Listing details copied.'),
                          ),
                        );
                      },
                      child: const Text('Copy details'),
                    ),
                    if (photo != null)
                      TextButton(
                        onPressed: () async {
                          final bytes = await photo.readAsBytes();
                          if (!context.mounted) return;
                          await saveDocumentToDevice(
                            context,
                            bytes: bytes,
                            fileName: photo.name,
                            mimeType: photo.mimeType ?? 'image/jpeg',
                          );
                        },
                        child: const Text('Save photo'),
                      ),
                  ],
                ),
              ],
            );
          },
        ),
      ),
    ),
  );
}
