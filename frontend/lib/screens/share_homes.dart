import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import '../services/api_service.dart';
import 'property_utils.dart';

class ShareHomes extends StatefulWidget {
  const ShareHomes({super.key, this.homes});
  final List<dynamic>? homes;

  @override
  State<ShareHomes> createState() => _ShareHomesState();
}

class _ShareHomesState extends State<ShareHomes> {
  final chosen = <String>{};
  List<dynamic> homes = [];
  String? message, error;
  bool working = true;
  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    setState(() {
      working = true;
      error = null;
    });
    try {
      final all = widget.homes ?? await ApiService.fetchProperties();
      if (!mounted) return;
      homes = all
          .where((h) => h['status'] == 'active' && h['id'] != null)
          .toList();
      if (homes.length == 1) chosen.add(homes.first['id']);
    } catch (_) {
      error = 'Unable to load active homes.';
    } finally {
      if (mounted) setState(() => working = false);
    }
  }

  Future<void> prepare() async {
    final selected = homes.where((h) => chosen.contains(h['id'])).toList();
    setState(() {
      working = true;
      error = null;
    });
    try {
      if (selected.length == 1) {
        await showPropertyShare(
          context,
          Map<String, dynamic>.from(selected.single),
        );
        return;
      }
      final parts = <String>[
        'Choose a home for your stay. Open each listing for photos, rates and dates.',
      ];
      for (final h in selected) {
        final url = await ApiService.propertyShareLink(h['id']);
        if (!mounted) return;
        final uri = Uri.tryParse(url);
        if (uri == null || uri.scheme != 'https' || uri.host.isEmpty) {
          throw const FormatException();
        }
        final city = propertyText(h['city']).trim();
        parts.add("${h['name']}${city.isEmpty ? '' : ' · $city'}\n$url");
      }
      message = parts.join('\n\n');
    } catch (_) {
      error =
          'Could not prepare every link. Check that the selected homes are active and retry.';
    } finally {
      if (mounted) setState(() => working = false);
    }
  }

  Future<void> send(bool whatsapp) async {
    try {
      if (whatsapp) {
        final uri = Uri.https('wa.me', '/', {'text': message!});
        if (!await launchUrl(uri, mode: LaunchMode.externalApplication)) {
          throw StateError('Unavailable');
        }
      } else {
        await Clipboard.setData(ClipboardData(text: message!));
        if (mounted) {
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(const SnackBar(content: Text('Home links copied.')));
        }
      }
    } catch (_) {
      if (mounted) {
        setState(() => error = 'Select the message and copy it manually.');
      }
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Share homes')),
    body: SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 660),
          child: ListView(
            padding: const EdgeInsets.all(18),
            children: [
              Text(
                message == null
                    ? 'Which homes would you like to share?'
                    : 'Review your message',
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              const SizedBox(height: 10),
              const Text(
                'Share one listing or send several links in one message. Only active homes are listed. Anyone with the links can open them.',
              ),
              const SizedBox(height: 16),
              if (working) const Text('Preparing homes…'),
              if (error != null)
                Text(
                  error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              if (message != null) ...[
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: SelectableText(message!),
                  ),
                ),
                FilledButton.icon(
                  onPressed: () => send(true),
                  icon: const Icon(Icons.chat_outlined),
                  label: const Text('Share on WhatsApp'),
                ),
                OutlinedButton.icon(
                  onPressed: () => send(false),
                  icon: const Icon(Icons.copy),
                  label: const Text('Copy message'),
                ),
                TextButton(
                  onPressed: () => setState(() {
                    message = null;
                    error = null;
                  }),
                  child: const Text('Edit selection'),
                ),
              ] else if (!working && homes.isEmpty) ...[
                if (error == null)
                  const Text('Add an active property to share its listing.'),
                OutlinedButton(onPressed: load, child: const Text('Refresh')),
              ] else ...[
                if (homes.length > 1)
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton(
                      onPressed: working
                          ? null
                          : () => setState(() {
                              if (chosen.length == homes.length) {
                                chosen.clear();
                              } else {
                                chosen.addAll(
                                  homes.map<String>((h) => h['id']),
                                );
                              }
                            }),
                      child: Text(
                        chosen.length == homes.length
                            ? 'Clear all'
                            : 'Select all',
                      ),
                    ),
                  ),
                for (final h in homes)
                  Card(
                    child: CheckboxListTile(
                      title: Text(h['name']),
                      subtitle: h['city'] == null ? null : Text(h['city']),
                      value: chosen.contains(h['id']),
                      onChanged: working
                          ? null
                          : (v) => setState(() {
                              error = null;
                              if (v == true) {
                                chosen.add(h['id']);
                              } else {
                                chosen.remove(h['id']);
                              }
                            }),
                    ),
                  ),
                FilledButton(
                  onPressed: working || chosen.isEmpty ? null : prepare,
                  child: Text(
                    chosen.length > 1
                        ? 'Preview ${chosen.length} links'
                        : 'Share listing',
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    ),
  );
}
