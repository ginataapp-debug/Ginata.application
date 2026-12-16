import 'package:flutter/material.dart';

class MessageBanner extends StatelessWidget {
  const MessageBanner({
    super.key,
    required this.title,
    required this.subtitle,
    required this.action,
  });
  final String title;
  final String subtitle;
  final Widget action;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      gradient: Theme.of(context).brightness == Brightness.dark
          ? const LinearGradient(colors: [Color(0xff38393f), Color(0xff151619)])
          : const LinearGradient(
              colors: [Color(0xff10483f), Color(0xff07645c), Color(0xff12766d)],
            ),
    ),
    child: ClipRect(
      child: CustomPaint(
        painter: const _Ripples(),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 8, 14),
          child: Row(
            children: [
              const CircleAvatar(
                backgroundColor: Color(0x33ffffff),
                foregroundColor: Color(0xfff7f9fa),
                child: Icon(Icons.forum_rounded, size: 21),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 18,
                        height: 1.2,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      subtitle,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Color(0xfff0f1f4),
                        fontSize: 12,
                        height: 1.3,
                      ),
                    ),
                  ],
                ),
              ),
              action,
            ],
          ),
        ),
      ),
    ),
  );
}

class _Ripples extends CustomPainter {
  const _Ripples();
  @override
  void paint(Canvas canvas, Size size) {
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..color = const Color(0x22d2ffdb);
    for (var i = 0; i < 12; i++) {
      canvas.drawCircle(
        Offset(size.width - 18, size.height + 12),
        32 + i * 9.0,
        line,
      );
    }
  }

  @override
  bool shouldRepaint(_Ripples oldDelegate) => false;
}
