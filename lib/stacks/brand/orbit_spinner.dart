import 'package:flutter/material.dart';

/// The app's loading spinner: a small planet circling, like on the website.
///
/// The app's code asks for Flutter's [CircularProgressIndicator] everywhere, and
/// scripts/stacks/rebrand.py puts this in its place at build time, so Absorb's
/// updates keep merging. It takes the same settings, and with a [value] it
/// is the usual ring, since that shows how far something has come.
///
/// The drawing is painted once and only turned after that, which is less work
/// for the phone than the ring, which is painted again for every frame.
class OrbitSpinner extends CircularProgressIndicator {
  const OrbitSpinner({
    super.key,
    super.value,
    super.backgroundColor,
    super.color,
    super.valueColor,
    super.strokeWidth,
    super.strokeAlign,
    super.semanticsLabel,
    super.semanticsValue,
    super.strokeCap,
    super.constraints,
  });

  @override
  // ignore: no_logic_in_create_state
  State<CircularProgressIndicator> createState() => _OrbitSpinnerState();
}

class _OrbitSpinnerState extends State<CircularProgressIndicator> with SingleTickerProviderStateMixin {
  late final AnimationController _turn = AnimationController(vsync: this, duration: const Duration(seconds: 1));

  @override
  void initState() {
    super.initState();
    _turnWhileWaiting();
  }

  @override
  void didUpdateWidget(CircularProgressIndicator oldWidget) {
    super.didUpdateWidget(oldWidget);
    _turnWhileWaiting();
  }

  void _turnWhileWaiting() {
    if (widget.value == null) {
      if (!_turn.isAnimating) _turn.repeat();
    } else {
      _turn.stop();
    }
  }

  @override
  void dispose() {
    _turn.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ring = widget;
    if (ring.value != null) {
      return CircularProgressIndicator(
        value: ring.value,
        backgroundColor: ring.backgroundColor,
        color: ring.color,
        valueColor: ring.valueColor,
        strokeWidth: ring.strokeWidth,
        strokeAlign: ring.strokeAlign,
        semanticsLabel: ring.semanticsLabel,
        semanticsValue: ring.semanticsValue,
        strokeCap: ring.strokeCap,
        constraints: ring.constraints,
      );
    }
    final theme = ProgressIndicatorTheme.of(context);
    final color =
        ring.valueColor?.value ?? ring.color ?? theme.color ?? Theme.of(context).colorScheme.primary;
    return Semantics(
      label: ring.semanticsLabel,
      value: ring.semanticsValue,
      child: ConstrainedBox(
        constraints: ring.constraints ?? theme.constraints ?? const BoxConstraints(minWidth: 36, minHeight: 36),
        child: RotationTransition(
          turns: _turn,
          child: RepaintBoundary(child: CustomPaint(painter: OrbitPainter(color))),
        ),
      ),
    );
  }
}

/// Iconaut's "orbit" (MIT, see scripts/stacks/icons/NOTICES.txt), on its 24 box.
class OrbitPainter extends CustomPainter {
  const OrbitPainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final scale = size.shortestSide / 24;
    canvas.translate((size.width - 24 * scale) / 2, (size.height - 24 * scale) / 2);
    canvas.scale(scale);
    final line = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 1.75;
    canvas.drawCircle(const Offset(12, 12), 3.24, line);
    canvas.drawPath(
      Path()
        ..moveTo(20.62, 11.4)
        ..arcToPoint(const Offset(12.6, 3.38), radius: const Radius.circular(8.64), largeArc: true),
      line,
    );
    canvas.drawCircle(const Offset(18.11, 5.89), 1.73, line);
  }

  @override
  bool shouldRepaint(OrbitPainter old) => old.color != color;
}
