import 'package:flutter/material.dart';
import '../widgets/ginata_notice.dart';
import '../services/notification_center.dart';

class NotificationStyles extends StatefulWidget {
  const NotificationStyles({super.key, this.standalone = false});
  final bool standalone;
  @override
  State<NotificationStyles> createState() => _NotificationStylesState();
}

class _NotificationStylesState extends State<NotificationStyles> {
  NoticeStyle selected = NoticePreference.current.value;
  int replay = 0;
  bool hidden = false, saving = false;
  final sample = HostNotification(
    id: 'style-preview',
    kind: 'booking_request',
    title: 'New booking request',
    body: 'Garden Villa · 2 guests · 3 nights',
    entityType: null,
    entityId: null,
    isRead: false,
    createdAt: DateTime.now(),
  );
  void choose(NoticeStyle value) => setState(() {
    selected = value;
    replay++;
    hidden = false;
  });
  Future<void> save() async {
    setState(() => saving = true);
    try {
      await NoticePreference.save(selected);
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(content: Text('${selected.label} saved on this device')),
        );
      if (!widget.standalone) Navigator.pop(context);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Could not save this style. Please try again.'),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Notification clouds'),
        actions: [
          IconButton(
            tooltip: 'Replay animation',
            icon: const Icon(Icons.replay_rounded),
            onPressed: () => choose(selected),
          ),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1080),
            child: LayoutBuilder(
              builder: (context, box) {
                final split =
                    box.maxWidth >= 760 ||
                    (box.maxWidth >= 590 && box.maxHeight < 440);
                final small = box.maxHeight < 400;
                final preview = Container(
                  margin: const EdgeInsets.fromLTRB(10, 4, 10, 6),
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(26),
                    gradient: RadialGradient(
                      radius: 1.1,
                      colors: [
                        Color.alphaBlend(
                          selected.glow.withValues(alpha: .23),
                          const Color(0xff13242b),
                        ),
                        const Color(0xff10141d),
                      ],
                    ),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (!small)
                        Padding(
                          padding: const EdgeInsets.only(top: 5),
                          child: Text(
                            '${selected.label}  ·  ${selected.motion}',
                            style: const TextStyle(
                              fontSize: 13,
                              color: Colors.white,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      if (hidden)
                        SizedBox(
                          height: 108,
                          child: Center(
                            child: TextButton.icon(
                              style: TextButton.styleFrom(
                                foregroundColor: Colors.white,
                              ),
                              onPressed: () => choose(selected),
                              icon: const Icon(Icons.replay),
                              label: const Text('Replay'),
                            ),
                          ),
                        )
                      else
                        GinataNotice(
                          key: ValueKey(replay),
                          preview: selected,
                          notification: sample,
                          onOpen: () => choose(selected),
                          onDismiss: () => setState(() => hidden = true),
                        ),
                      if (!small)
                        const Padding(
                          padding: EdgeInsets.only(bottom: 4),
                          child: Text(
                            'Sample alert · Tap to replay',
                            style: TextStyle(
                              color: Color(0xffd5e1e4),
                              fontSize: 12,
                            ),
                          ),
                        ),
                    ],
                  ),
                );
                final choices = LayoutBuilder(
                  builder: (context, c) {
                    final count = (c.maxWidth / 148).floor().clamp(1, 3);
                    return GridView.builder(
                      padding: const EdgeInsets.all(12),
                      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: count,
                        mainAxisExtent:
                            76 + MediaQuery.textScalerOf(context).scale(28),
                        crossAxisSpacing: 9,
                        mainAxisSpacing: 9,
                      ),
                      itemCount: NoticeStyle.values.length,
                      itemBuilder: (context, i) {
                        final style = NoticeStyle.values[i];
                        final active = style == selected;
                        return Semantics(
                          selected: active,
                          button: true,
                          label: '${i + 1}. ${style.label}, ${style.motion}',
                          child: Material(
                            color: active
                                ? colors.surfaceContainerHighest
                                : colors.surface,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(18),
                              side: BorderSide(
                                color: active
                                    ? colors.primary
                                    : colors.outlineVariant,
                                width: active ? 2 : 1,
                              ),
                            ),
                            clipBehavior: Clip.antiAlias,
                            child: InkWell(
                              onTap: saving ? null : () => choose(style),
                              child: ExcludeSemantics(
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    SizedBox(
                                      height: 64,
                                      width:double.infinity,
                                      child: Stack(
                                        alignment: Alignment.center,
                                        children: [
                                          Positioned(
                                            left: 10,
                                            top: 0,
                                            child: Text(
                                              (i + 1).toString().padLeft(
                                                2,
                                                '0',
                                              ),
                                              style: TextStyle(
                                                fontSize: 11,
                                                color: colors.onSurfaceVariant,
                                              ),
                                            ),
                                          ),
                                          CustomPaint(
                                            painter: CloudPainter(
                                              style,
                                              1,
                                              compact: true,
                                            ),
                                            child: SizedBox(
                                              width: 78,
                                              height: 29,
                                              child: Icon(
                                                style.icon,
                                                size: 17,
                                                color: style.ink,
                                              ),
                                            ),
                                          ),
                                          if (active)
                                            Positioned(
                                              top: 0,
                                              right: 8,
                                              child: Icon(
                                                Icons.check_circle,
                                                size: 16,
                                                color: colors.primary,
                                              ),
                                            ),
                                        ],
                                      ),
                                    ),
                                    Text(
                                      style.label,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontWeight: FontWeight.w600,
                                        fontSize: 13,
                                        color: colors.onSurface,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        );
                      },
                    );
                  },
                );
                final button = Padding(
                  padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
                  child: SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      onPressed: saving ? null : save,
                      child: Text(
                        'Use ${selected.label}',
                        textAlign: TextAlign.center,
                      ),
                    ),
                  ),
                );
                if (split) {
                  return Row(
                    children: [
                      Expanded(
                        flex: 4,
                        child: SingleChildScrollView(
                          child: Column(children: [preview, button]),
                        ),
                      ),
                      Expanded(flex: 5, child: choices),
                    ],
                  );
                }
                return Column(
                  children: [
                    ConstrainedBox(
                      constraints: BoxConstraints(
                        maxHeight: box.maxHeight * .44,
                      ),
                      child: SingleChildScrollView(child: preview),
                    ),
                    Expanded(child: choices),
                    button,
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}
