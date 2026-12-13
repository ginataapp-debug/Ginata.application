import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import '../services/api_service.dart';

Future<void> shareCheckIn(BuildContext context, String reservationId) async {
  final messenger = ScaffoldMessenger.of(context);
  try {
    final form = await ApiService.generateGuestForm(reservationId);
    if (!context.mounted) return;
    final token = form['token'];
    if (token is! String || token.isEmpty || form['token_revoked'] == true) {
      throw const ApiException(409, 'This form is unavailable.');
    }
    if (form['submitted_at'] != null) {
      messenger.showSnackBar(
        const SnackBar(
          content: Text('Already submitted. Open Guest Check-ins to review.'),
        ),
      );
      return;
    }
    final link =
        '${ApiService.baseUrl}/public/forms/${Uri.encodeComponent(token)}/fill';
    final action = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        scrollable: true,
        title: const Text('Share check-in form'),
        content: Text(
          "This private link belongs to ${form['guest_name'] ?? 'this guest'}. Send it directly to them.",
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Close'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, 'whatsapp'),
            child: const Text('WhatsApp'),
          ),
          FilledButton.icon(
            onPressed: () => Navigator.pop(ctx, 'copy'),
            icon: const Icon(Icons.copy),
            label: const Text('Copy link'),
          ),
        ],
      ),
    );
    if (action == null || !context.mounted) return;
    if (action == 'whatsapp') {
      final message =
          'Welcome! Please complete your guest check-in before arrival. $link';
      final opened = await launchUrl(
        Uri.https('wa.me', '/', {'text': message}),
        mode: LaunchMode.externalApplication,
      );
      if (opened) return;
    }
    await Clipboard.setData(ClipboardData(text: link));
    if (messenger.mounted) {
      messenger.showSnackBar(
        const SnackBar(content: Text('Check-in link copied.')),
      );
    }
  } catch (error) {
    if (messenger.mounted) {
      messenger.showSnackBar(
        SnackBar(content: Text('Could not share check-in. $error')),
      );
    }
  }
}
