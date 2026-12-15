import 'package:flutter/material.dart';
import '../services/notification_center.dart';
import '../theme/ginata_theme.dart';

/// A compact, dismissible foreground update. Details remain in the inbox.
class GinataNotice extends StatelessWidget {
  const GinataNotice({
    super.key,
    required this.notification,
    required this.onOpen,
    required this.onDismiss,
  });

  final HostNotification notification;
  final VoidCallback onOpen;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final finish = GinataFinish.of(context);
    final palette = Theme.of(context).colorScheme;
    final radius = BorderRadius.circular(finish.radius(20));
    return SafeArea(
      child: Align(
        alignment: Alignment.topCenter,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 460),
            child: TweenAnimationBuilder<double>(
              duration: MediaQuery.disableAnimationsOf(context)
                  ? Duration.zero
                  : const Duration(milliseconds: 230),
              tween: Tween(begin: 0, end: 1),
              curve: Curves.easeOutCubic,
              builder: (_, t, child) => Transform.translate(
                offset: Offset(0, -16 * (1 - t)),
                child: Opacity(opacity: t, child: child),
              ),
              child: Dismissible(
                key: ValueKey(notification.id),
                onDismissed: (_) => onDismiss(),
                resizeDuration: null,
                child: Material(
                  color: palette.primary,
                  shadowColor: palette.primary.withValues(alpha: .48),
                  elevation: 10,
                  borderRadius: radius,
                  clipBehavior: Clip.antiAlias,
                  child: Row(
                    children: [
                      Expanded(
                        child: Semantics(
                          liveRegion: true,
                          button: true,
                          child: InkWell(
                            onTap: onOpen,
                            child: Padding(
                              padding: const EdgeInsets.fromLTRB(12, 12, 0, 12),
                              child: Row(
                                children: [
                                  Container(
                                    width: 36,
                                    height: 36,
                                    padding: const EdgeInsets.all(6),
                                    decoration: BoxDecoration(
                                      color: palette.surface,
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                    child: Image.asset(
                                      'assets/images/brand_mark.png',
                                      cacheWidth: 88,
                                      excludeFromSemantics: true,
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      mainAxisSize: MainAxisSize.min,
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          notification.title,
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontSize: 14,
                                            color: palette.onPrimary,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                        if (notification.body.isNotEmpty)
                                          Text(
                                            notification.body,
                                            maxLines: 2,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              fontSize: 12,
                                              color: palette.onPrimary
                                                  .withValues(alpha: .92),
                                            ),
                                          ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: 'Dismiss notification',
                        onPressed: onDismiss,
                        color: palette.onPrimary,
                        icon: const Icon(Icons.close_rounded, size: 20),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
