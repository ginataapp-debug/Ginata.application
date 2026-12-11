import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../services/api_service.dart';

class ProfileAvatarButton extends StatelessWidget {
  const ProfileAvatarButton({super.key, required this.name, this.size = 34});

  final String name;
  final double size;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<String>(
      valueListenable: ApiService.profileAvatar,
      builder: (context, url, _) => IconButton(
        tooltip: 'Profile picture',
        padding: const EdgeInsets.all(5),
        onPressed: () => showModalBottomSheet<void>(
          context: context,
          showDragHandle: true,
          useSafeArea: true,
          builder: (_) => _ProfilePictureSheet(name: name),
        ),
        icon: _ProfileAvatar(name: name, url: url, size: size),
      ),
    );
  }
}

class _ProfileAvatar extends StatelessWidget {
  const _ProfileAvatar({
    required this.name,
    required this.url,
    required this.size,
  });

  final String name;
  final String url;
  final double size;

  @override
  Widget build(BuildContext context) {
    final words = name
        .trim()
        .split(RegExp(r'\s+'))
        .where((word) => word.isNotEmpty);
    final initials = words
        .take(2)
        .map((word) => word.characters.first)
        .join()
        .toUpperCase();
    final scheme = Theme.of(context).colorScheme;
    final fallback = ColoredBox(
      color: scheme.primaryContainer,
      child: Center(
        child: Text(
          initials.isEmpty ? 'G' : initials,
          style: TextStyle(
            color: scheme.onPrimaryContainer,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
    return ClipOval(
      child: SizedBox.square(
        dimension: size,
        child: url.isEmpty
            ? fallback
            : Image.network(
                url,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => fallback,
              ),
      ),
    );
  }
}

class _ProfilePictureSheet extends StatefulWidget {
  const _ProfilePictureSheet({required this.name});

  final String name;

  @override
  State<_ProfilePictureSheet> createState() => _ProfilePictureSheetState();
}

class _ProfilePictureSheetState extends State<_ProfilePictureSheet> {
  bool _busy = false;
  String? _message;

  Future<void> _save({required bool remove}) async {
    final session = ApiService.authToken;
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      if (remove) {
        await ApiService.removeProfileAvatar();
      } else {
        final photo = await FilePicker.pickFile(type: FileType.image);
        if (photo == null || !mounted) return;
        const imageLimit = 5 * 1024 * 1024;
        final size = await photo.length();
        if (!mounted) return;
        if (size == null || size > imageLimit) {
          setState(() => _message = 'Choose an image under 5 MB.');
          return;
        }
        final bytes = await photo.readAsBytes();
        if (!mounted || ApiService.authToken != session) return;
        await ApiService.uploadProfileAvatar(bytes, photo.name);
      }
      if (mounted) Navigator.of(context).pop();
    } on ApiException catch (error) {
      if (mounted) setState(() => _message = error.message);
    } catch (_) {
      if (mounted) {
        setState(
          () => _message = 'Could not update your photo. Please try again.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
        child: ValueListenableBuilder<String>(
          valueListenable: ApiService.profileAvatar,
          builder: (context, url, _) => Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _ProfileAvatar(name: widget.name, url: url, size: 72),
              const SizedBox(height: 12),
              Text(
                'Profile picture',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              Text(widget.name, textAlign: TextAlign.center),
              const SizedBox(height: 12),
              if (_busy) const LinearProgressIndicator(),
              if (_message != null)
                Semantics(liveRegion: true, child: Text(_message!)),
              const SizedBox(height: 10),
              FilledButton.icon(
                onPressed: _busy ? null : () => _save(remove: false),
                icon: const Icon(Icons.photo_outlined),
                label: Text(url.isEmpty ? 'Choose photo' : 'Change photo'),
              ),
              if (url.isNotEmpty)
                TextButton(
                  onPressed: _busy ? null : () => _save(remove: true),
                  child: const Text('Remove from profile'),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
