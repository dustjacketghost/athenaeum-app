import 'dart:async';

import 'package:flutter/material.dart';

import '../../main.dart' show einkModeNotifier;
import '../notifications/notification_bell.dart';
import 'update_box.dart';
import 'update_notice.dart';

/// Athenaeum: a small "Update ready" bubble under the bell, with a wiggle
/// of the bell. It shows once for each new version, as soon as the bell can be
/// seen, and leaves by itself.
class UpdateBubble extends StatefulWidget {
  final Widget child;
  const UpdateBubble({super.key, required this.child});

  static const showFor = Duration(seconds: 6);

  @override
  State<UpdateBubble> createState() => _UpdateBubbleState();
}

class _UpdateBubbleState extends State<UpdateBubble> with SingleTickerProviderStateMixin {
  final _portal = OverlayPortalController();
  final _link = LayerLink();
  late final AnimationController _pop = AnimationController(vsync: this, duration: const Duration(milliseconds: 220));
  Timer? _leave;
  ScrollPosition? _scroll;
  bool _onScreen = false;

  @override
  void initState() {
    super.initState();
    UpdateNotice.instance.addListener(_noticeChanged);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Another tab, or a page or box over this one, hides the bell.
    _onScreen = Visibility.of(context) && (ModalRoute.isCurrentOf(context) ?? true);
    final scroll = Scrollable.maybeOf(context)?.position;
    if (!identical(scroll, _scroll)) {
      _scroll?.removeListener(_showIfDue);
      _scroll = scroll?..addListener(_showIfDue);
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _onScreen ? _showIfDue() : _hide(now: true);
    });
  }

  @override
  void dispose() {
    UpdateNotice.instance.removeListener(_noticeChanged);
    _scroll?.removeListener(_showIfDue);
    _leave?.cancel();
    _pop.dispose();
    super.dispose();
  }

  bool get _still => einkModeNotifier.value || MediaQuery.disableAnimationsOf(context);

  void _noticeChanged() {
    if (UpdateNotice.instance.unread == 0) _hide(now: true);
    _showIfDue();
  }

  void _showIfDue() {
    if (!mounted || !_onScreen || _portal.isShowing || !UpdateNotice.instance.bubbleDue) return;
    // Scrolled away with the page's header: it waits for the way back up.
    if (_scroll != null && _scroll!.hasPixels && _scroll!.pixels > 8) return;
    _portal.show();
    _still ? _pop.value = 1 : _pop.forward(from: 0);
    _leave = Timer(UpdateBubble.showFor, _hide);
    notificationNudges.value++;
    unawaited(UpdateNotice.instance.bubbleShown());
  }

  Future<void> _hide({bool now = false}) async {
    _leave?.cancel();
    if (!_portal.isShowing) return;
    if (!now && !_still) await _pop.reverse().orCancel.catchError((_) {});
    if (mounted && _portal.isShowing) _portal.hide();
  }

  void _install() {
    final info = UpdateNotice.instance.info;
    if (info == null) return;
    unawaited(UpdateNotice.instance.markRead());
    installUpdate(context, info);
  }

  @override
  Widget build(BuildContext context) {
    return CompositedTransformTarget(
      link: _link,
      child: OverlayPortal(
        controller: _portal,
        overlayChildBuilder: (overlay) {
          final direction = Directionality.of(context);
          return Align(
            alignment: Alignment.topLeft,
            child: CompositedTransformFollower(
              link: _link,
              showWhenUnlinked: false,
              targetAnchor: AlignmentDirectional.bottomEnd.resolve(direction),
              followerAnchor: AlignmentDirectional.topEnd.resolve(direction),
              offset: const Offset(0, 3),
              child: FadeTransition(
                opacity: _pop,
                child: ScaleTransition(
                  scale: Tween(begin: 0.7, end: 1.0).animate(CurvedAnimation(parent: _pop, curve: Curves.easeOutBack)),
                  alignment: AlignmentDirectional.topEnd.resolve(direction),
                  child: _Bubble(onTap: _install),
                ),
              ),
            ),
          );
        },
        child: widget.child,
      ),
    );
  }
}

class _Bubble extends StatelessWidget {
  final VoidCallback onTap;
  const _Bubble({required this.onTap});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Semantics(
      liveRegion: true,
      button: true,
      child: Material(
        color: Color.alphaBlend(cs.primary.withValues(alpha: 0.16), cs.surfaceContainerHigh),
        elevation: 8,
        shadowColor: Colors.black,
        shape: _BubbleShape(cs.primary.withValues(alpha: 0.45)),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(12, 8 + _BubbleShape.tip, 16, 8),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(Icons.system_update_rounded, size: 22, color: cs.primary),
              const SizedBox(width: 10),
              Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Update ready',
                    style: TextStyle(fontSize: 14, height: 1.35, fontWeight: FontWeight.w700, color: cs.onSurface)),
                Text('Tap to install', style: TextStyle(fontSize: 12, height: 1.35, color: cs.onSurfaceVariant)),
              ]),
            ]),
          ),
        ),
      ),
    );
  }
}

/// A rounded box with a tip on top, under the middle of the bell.
class _BubbleShape extends ShapeBorder {
  static const tip = 7.0;
  static const _tipFromEnd = 18.0;

  final Color line;
  const _BubbleShape(this.line);

  @override
  EdgeInsetsGeometry get dimensions => const EdgeInsets.only(top: tip);

  @override
  Path getOuterPath(Rect rect, {TextDirection? textDirection}) {
    final box = Rect.fromLTRB(rect.left, rect.top + tip, rect.right, rect.bottom);
    final x = textDirection == TextDirection.rtl ? box.left + _tipFromEnd : box.right - _tipFromEnd;
    return Path.combine(
      PathOperation.union,
      Path()..addRRect(RRect.fromRectAndRadius(box, const Radius.circular(16))),
      Path()
        ..moveTo(x - tip, box.top + 1)
        ..lineTo(x, rect.top)
        ..lineTo(x + tip, box.top + 1)
        ..close(),
    );
  }

  @override
  Path getInnerPath(Rect rect, {TextDirection? textDirection}) => getOuterPath(rect, textDirection: textDirection);

  @override
  void paint(Canvas canvas, Rect rect, {TextDirection? textDirection}) => canvas.drawPath(
      getOuterPath(rect, textDirection: textDirection),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = line);

  @override
  ShapeBorder scale(double t) => this;
}
