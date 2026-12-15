import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import '../../data/models/tts_models.dart';

/// Broadcast-booth ON AIR status lamp that pulses while speaking or fetching audio.
class OnAirBadge extends StatefulWidget {
  const OnAirBadge({super.key, required this.status});

  final PlaybackStatus status;

  @override
  State<OnAirBadge> createState() => _OnAirBadgeState();
}

class _OnAirBadgeState extends State<OnAirBadge>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    );
    _syncAnimation();
  }

  @override
  void didUpdateWidget(covariant OnAirBadge oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.status != widget.status) {
      _syncAnimation();
    }
  }

  void _syncAnimation() {
    if (widget.status == PlaybackStatus.playing ||
        widget.status == PlaybackStatus.loading) {
      _controller.repeat(reverse: true);
    } else {
      _controller.stop();
      _controller.value = 1.0;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final booth = context.booth;
    final isLive = widget.status == PlaybackStatus.playing ||
        widget.status == PlaybackStatus.loading;
    final isPaused = widget.status == PlaybackStatus.paused;

    final borderColor = isLive
        ? booth.onAir
        : isPaused
            ? Colors.amberAccent.withValues(alpha: 0.7)
            : Colors.white.withValues(alpha: 0.3);
    final bgColor = isLive
        ? booth.onAir.withValues(alpha: 0.25)
        : isPaused
            ? Colors.amber.withValues(alpha: 0.18)
            : Colors.white.withValues(alpha: 0.08);
    final dotColor = isLive
        ? booth.onAir
        : isPaused
            ? Colors.amberAccent
            : Colors.white.withValues(alpha: 0.45);

    return Semantics(
      liveRegion: true,
      label: '재생 상태: ${widget.status.lampLabel}',
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
        decoration: BoxDecoration(
          color: bgColor,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: borderColor),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            FadeTransition(
              opacity: isLive
                  ? Tween<double>(begin: 0.35, end: 1.0).animate(_controller)
                  : const AlwaysStoppedAnimation<double>(1.0),
              child: Container(
                width: 9,
                height: 9,
                decoration: BoxDecoration(
                  color: dotColor,
                  shape: BoxShape.circle,
                  boxShadow: isLive
                      ? [
                          BoxShadow(
                            color: booth.onAir.withValues(alpha: 0.8),
                            blurRadius: 8,
                          ),
                        ]
                      : null,
                ),
              ),
            ),
            const SizedBox(width: 7),
            Text(
              widget.status.lampLabel,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
