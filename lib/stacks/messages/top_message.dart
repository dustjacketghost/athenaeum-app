import 'dart:async';

import 'package:flutter/material.dart';

import '../../services/player_settings.dart';
import '../site_icons.dart';
import 'screen_reader.dart';

final _problemIcons = {
  Icons.error_outline_rounded,
  Icons.error_rounded,
  Icons.warning_amber_rounded,
  SiteIcons.circleAlert,
};

/// Athenaeum: where the app's short messages sit, under the status bar and
/// clear of the tab bar and the player's buttons. Goes in an Overlay.
class TopMessagePlace extends StatelessWidget {
  final Widget child;
  const TopMessagePlace({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    return Positioned(
      top: MediaQuery.viewPaddingOf(context).top + 8,
      left: 16,
      right: 16,
      child: Center(
        child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 420), child: child),
      ),
    );
  }
}

/// A [MessagePill] that drops in from the top, stays for [showFor] and leaves.
/// Tapping it runs [onTap], or just puts it away when there is none; swiping
/// up always puts it away.
class TopMessage extends StatefulWidget {
  final String message;
  final IconData? icon;
  final String? action;
  final VoidCallback? onTap;
  final VoidCallback onDone;

  const TopMessage({super.key, required this.message, this.icon, this.action, this.onTap, required this.onDone});

  /// Something to tap needs time to be reached, and a long message to be read.
  static Duration showFor(String message, {required bool canTap}) =>
      Duration(seconds: canTap ? 6 : (message.length > 40 ? 4 : 2));

  @override
  State<TopMessage> createState() => _TopMessageState();
}

class _TopMessageState extends State<TopMessage> with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 280),
    reverseDuration: const Duration(milliseconds: 200),
  );
  late final Animation<Offset> _slide = Tween(begin: const Offset(0, -0.5), end: Offset.zero)
      .animate(CurvedAnimation(parent: _controller, curve: Curves.easeOutCubic, reverseCurve: Curves.easeIn));
  Timer? _timer;
  bool _still = false;
  bool _started = false;
  bool _leaving = false;
  bool _acted = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _still = PlayerSettings.einkMode || MediaQuery.disableAnimationsOf(context);
    if (_started) return;
    _started = true;
    _still ? _controller.value = 1 : _controller.forward();
    final canTap = widget.onTap != null;
    _timer = Timer(TopMessage.showFor(widget.message, canTap: canTap), _leave);
    if (canTap) unawaited(_waitForScreenReader());
  }

  /// A screen reader's user needs as long as it takes to reach the action.
  Future<void> _waitForScreenReader() async {
    if (await ScreenReader.isOn(context)) _timer?.cancel();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  void _leave() {
    if (_leaving) return;
    _leaving = true;
    if (_still) {
      widget.onDone();
    } else {
      _controller.reverse().then((_) => widget.onDone());
    }
  }

  void _tapped() {
    final onTap = widget.onTap;
    if (onTap == null) return _leave();
    // Still counts while it is on its way out.
    if (_acted) return;
    _acted = _leaving = true;
    widget.onDone();
    onTap();
  }

  void _dragged(DragUpdateDetails details) {
    if ((details.primaryDelta ?? 0) < 0) _leave();
  }

  @override
  Widget build(BuildContext context) {
    return TopMessagePlace(
      child: FadeTransition(
        opacity: _controller,
        child: SlideTransition(
          position: _slide,
          child: Semantics(
            liveRegion: true,
            button: widget.onTap != null,
            onDismiss: _leave,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: _tapped,
              onVerticalDragUpdate: _dragged,
              child: MessagePill(message: widget.message, icon: widget.icon, action: widget.action),
            ),
          ),
        ),
      ),
    );
  }
}

/// The look of a short message: the color of a Settings row, with an accent
/// icon. Problems get the theme's error color, [action] a filled button.
class MessagePill extends StatelessWidget {
  final String message;
  final IconData? icon;
  final String? action;

  const MessagePill({super.key, required this.message, this.icon, this.action});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final eink = PlayerSettings.einkMode;
    final problem = _problemIcons.contains(icon);
    final accent = eink ? cs.onSurface : (problem ? cs.error : cs.primary);
    final line = eink
        ? BorderSide(color: cs.onSurface, width: 1.5)
        : BorderSide(color: problem ? cs.error.withValues(alpha: 0.55) : cs.outlineVariant);
    return Material(
      color: eink ? cs.surface : cs.surfaceContainerHighest,
      elevation: eink ? 0 : 6,
      shadowColor: Colors.black,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22), side: line),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 44),
        child: Padding(
          padding: EdgeInsetsDirectional.fromSTEB(icon == null ? 18 : 14, 6, action == null ? 18 : 6, 6),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(icon, size: 20, color: accent),
                const SizedBox(width: 10),
              ],
              Flexible(
                child: Text(
                  message,
                  maxLines: 4,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodyMedium?.copyWith(color: cs.onSurface, fontWeight: FontWeight.w500),
                ),
              ),
              if (action != null) ...[
                const SizedBox(width: 12),
                _Action(label: action!, fill: accent, ink: eink ? cs.surface : cs.onPrimary),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _Action extends StatelessWidget {
  final String label;
  final Color fill;
  final Color ink;
  const _Action({required this.label, required this.fill, required this.ink});

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(minHeight: 32),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
      decoration: ShapeDecoration(color: fill, shape: const StadiumBorder()),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(Icons.undo_rounded, size: 16, color: ink),
        const SizedBox(width: 6),
        Text(label,
            style: Theme.of(context).textTheme.labelLarge?.copyWith(color: ink, fontWeight: FontWeight.w700)),
      ]),
    );
  }
}
