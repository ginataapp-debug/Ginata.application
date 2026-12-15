import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import '../services/api_service.dart';
import 'property_utils.dart';

const storefrontSharing = bool.fromEnvironment('STOREFRONT_SHARING');

class ShareHomes extends StatefulWidget {
  const ShareHomes({super.key, this.homes});
  final List<dynamic>? homes;

  @override
  State<ShareHomes> createState() => _ShareHomesState();
}

class _ShareHomesState extends State<ShareHomes> {
  final chosen = <String>{};
  String search = '';
  Uri? storefront;
  bool matches(dynamic h) =>
      "${h['name']} ${h['city'] ?? ''}".toLowerCase().contains(search);
  List<dynamic> get ordered => [
    for (final id in chosen) homes.firstWhere((home) => home['id'] == id),
  ];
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
      chosen.clear();
      if (homes.length == 1) chosen.add(homes.first['id']);
    } catch (_) {
      error = 'Unable to load active homes.';
    } finally {
      if (mounted) setState(() => working = false);
    }
  }

  Future<void> prepare() async {
    final selected = ordered;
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

  Future<void> createStorefront({bool allActive = false}) async {
    final selection = allActive ? List.of(homes) : ordered;
    final ids = selection.map((home) => home['id'] as String).toList();
    if (allActive) ids.sort();
    final allow = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        scrollable: true,
        title: Text(
          allActive
              ? 'Share all ${ids.length} active homes?'
              : 'Publish homes to a storefront?',
        ),
        content: Text(
          'Anyone with this link can view these listings. Future additions stay private. '
          'Booking settings stay unchanged.\n\n'
          '${selection.map((home) => home['name']).join(', ')}.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Publish and create link'),
          ),
        ],
      ),
    );
    if (allow != true || !mounted) return;
    setState(() {
      working = true;
      error = null;
    });
    try {
      final draft = await ApiService.request(
        'POST',
        '/listing-collections',
        body: {
          if (allActive)
            'all_active_digest': sha256
                .convert(utf8.encode(ids.join('\n')))
                .toString()
          else
            'property_ids': ids,
          'publish_selected': true,
        },
      );
      final url = Uri.parse(draft['url'] as String);
      if (url.scheme != 'https' || !url.hasAuthority) {
        throw const FormatException();
      }
      if (mounted) {
        setState(() {
          storefront = url;
          message = 'Explore these homes for your stay.\n$url';
        });
      }
    } catch (failure) {
      if (mounted) {
        setState(
          () => error = failure is ApiException
              ? failure.message
              : 'Could not prepare the storefront link.',
        );
      }
    } finally {
      if (mounted) setState(() => working = false);
    }
  }

  Future<void> manageStorefronts() async {
    setState(() {
      working = true;
      error = null;
    });
    try {
      final collections =
          await ApiService.request('GET', '/listing-collections') as List;
      if (!mounted) return;
      final active = collections
          .where((item) => item['revoked'] == false)
          .toList();
      final id = await showDialog<String>(
        context: context,
        builder: (ctx) => SimpleDialog(
          title: const Text('Active storefront links'),
          children: [
            if (active.isEmpty)
              const Padding(
                padding: EdgeInsets.all(24),
                child: Text('You have no active storefront links.'),
              ),
            for (final item in active)
              SimpleDialogOption(
                onPressed: () => Navigator.pop(ctx, item['id']),
                child: ListTile(
                  title: Text((item['property_names'] as List).join(', ')),
                  subtitle: Text(
                    'Created ${(item['created_at'] as String).split('T').first}',
                  ),
                  trailing: const Text('Revoke'),
                ),
              ),
            SimpleDialogOption(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Close'),
            ),
          ],
        ),
      );
      if (id == null || !mounted) return;
      final revoke = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Revoke this storefront link?'),
          content: const Text(
            'Guests will no longer be able to open this storefront. Individual listing links already shared will still work.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Revoke link'),
            ),
          ],
        ),
      );
      if (revoke != true || !mounted) return;
      await ApiService.request(
        'DELETE',
        '/listing-collections/${Uri.encodeComponent(id)}',
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Storefront link revoked.')),
        );
      }
    } catch (failure) {
      if (mounted) {
        setState(
          () => error = failure is ApiException
              ? failure.message
              : 'Could not manage storefront links.',
        );
      }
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
              Text(
                storefront != null
                    ? 'Save the link now. For privacy it can only be shown once.'
                    : 'Choose homes in guest viewing order. Tap a number to move a home to first. Anyone with the links can open them.',
              ),
              const SizedBox(height: 16),
              if (working) const Text('Preparing homes…'),
              if (error != null)
                Text(
                  error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              if (error != null && homes.isNotEmpty && message == null)
                TextButton(
                  onPressed: working ? null : load,
                  child: const Text('Reload active homes'),
                ),
              if (message != null) ...[
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: SelectableText(message!),
                  ),
                ),
                if (storefront != null)
                  OutlinedButton.icon(
                    icon: const Icon(Icons.open_in_new),
                    label: const Text('Preview storefront'),
                    onPressed: () async {
                      try {
                        if (await launchUrl(
                          storefront!,
                          mode: LaunchMode.externalApplication,
                        )) {
                          return;
                        }
                      } catch (_) {}
                      if (mounted) {
                        setState(
                          () => error =
                              'Copy the link to open it in your browser.',
                        );
                      }
                    },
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
                    storefront = null;
                    search = '';
                    error = null;
                  }),
                  child: const Text('Edit selection'),
                ),
              ] else if (!working && homes.isEmpty) ...[
                if (error == null)
                  const Text('Add an active property to share its listing.'),
                OutlinedButton(onPressed: load, child: const Text('Refresh')),
              ] else ...[
                if (homes.length > 1 && search.isEmpty) ...[
                  FilledButton.icon(
                    icon: const Icon(Icons.ios_share),
                    label: Text('Share all ${homes.length} active homes'),
                    onPressed: working
                        ? null
                        : () async {
                            if (storefrontSharing) {
                              await createStorefront(allActive: true);
                            } else {
                              setState(() {
                                chosen
                                  ..clear()
                                  ..addAll(homes.map<String>((h) => h['id']));
                              });
                              await prepare();
                            }
                          },
                  ),
                  const SizedBox(height: 8),
                ],
                if (homes.length > 4)
                  TextField(
                    decoration: const InputDecoration(
                      prefixIcon: Icon(Icons.search),
                      labelText: 'Search homes or cities',
                    ),
                    onChanged: (value) =>
                        setState(() => search = value.trim().toLowerCase()),
                  ),
                if (homes.length > 1 && search.isEmpty)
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
                if (search.isNotEmpty && !homes.any(matches))
                  const Text(
                    'No matching homes. Try a different name or city.',
                  ),
                for (final h in homes.where(matches))
                  Card(
                    color: chosen.contains(h['id'])
                        ? Theme.of(context).colorScheme.secondaryContainer
                        : null,
                    child: CheckboxListTile(
                      secondary: chosen.contains(h['id'])
                          ? IconButton(
                              tooltip: 'Move ${h['name']} to first',
                              onPressed: working || chosen.first == h['id']
                                  ? null
                                  : () => setState(() {
                                      final rest = chosen.toList();
                                      chosen
                                        ..clear()
                                        ..add(h['id'])
                                        ..addAll(rest);
                                    }),
                              icon: CircleAvatar(
                                child: Text(
                                  '${chosen.toList().indexOf(h['id']) + 1}',
                                ),
                              ),
                            )
                          : null,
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
                if (storefrontSharing && chosen.length > 50)
                  const Text(
                    'Use Share all for the full portfolio or choose up to 50 homes for a custom link.',
                  ),
                if (storefrontSharing &&
                    chosen.length >= 2 &&
                    chosen.length <= 50)
                  OutlinedButton(
                    onPressed: working ? null : () => createStorefront(),
                    child: const Text('Create one storefront link'),
                  ),
                if (storefrontSharing)
                  TextButton(
                    onPressed: working ? null : manageStorefronts,
                    child: const Text('Manage storefront links'),
                  ),
              ],
            ],
          ),
        ),
      ),
    ),
  );
}
