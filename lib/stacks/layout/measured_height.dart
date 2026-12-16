import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

/// Lays its child out at the child's own height, whatever height it is
/// given, and reports that height after each frame in which it changed.
///
/// The Library header is a SliverAppBar, which needs its height up front.
/// The fixed heights it used came from Absorb, which has no ATHENAEUM line
/// over the title, so on phones the search bar was cut off. Measuring the
/// real content keeps the bar tall enough at any text size.
class StacksMeasuredHeight extends SingleChildRenderObjectWidget {
  const StacksMeasuredHeight({super.key, required this.onHeight, super.child});

  final ValueChanged<double>? onHeight;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      RenderStacksMeasuredHeight(onHeight);

  @override
  void updateRenderObject(
    BuildContext context,
    RenderStacksMeasuredHeight renderObject,
  ) {
    renderObject.onHeight = onHeight;
  }
}

class RenderStacksMeasuredHeight extends RenderProxyBox {
  RenderStacksMeasuredHeight(this._onHeight);

  ValueChanged<double>? _onHeight;
  set onHeight(ValueChanged<double>? value) {
    if (value == _onHeight) return;
    _onHeight = value;
    _reported = null;
    markNeedsLayout();
  }

  double? _reported;

  @override
  void performLayout() {
    final child = this.child;
    if (child == null) {
      size = constraints.smallest;
      return;
    }
    child.layout(
      BoxConstraints(
        minWidth: constraints.minWidth,
        maxWidth: constraints.maxWidth,
      ),
      parentUsesSize: true,
    );
    size = constraints.constrain(child.size);
    final height = child.size.height;
    if (_onHeight == null || height == _reported) return;
    _reported = height;
    SchedulerBinding.instance.addPostFrameCallback((_) {
      if (attached && _reported == height) _onHeight?.call(height);
    });
  }
}

/// The Library header's measured height, kept apart for searching and
/// browsing, so switching between them doesn't wait a frame for a new
/// measure. Until a mode is measured, Absorb's own fixed heights stand in.
class StacksHeaderHeights {
  StacksHeaderHeights({required this.onChange});

  /// Called when a measure changes a height, to rebuild the header.
  final VoidCallback onChange;
  final _heights = <bool, double>{};

  /// Hands [StacksMeasuredHeight] a listener for the header as built in
  /// this mode. The same one each time, so a rebuild doesn't remeasure.
  ValueChanged<double> listenerFor({required bool searching}) =>
      searching ? _searching : _browsing;

  late final ValueChanged<double> _searching = _listener(true);
  late final ValueChanged<double> _browsing = _listener(false);

  ValueChanged<double> _listener(bool searching) => (height) {
    if (_heights[searching] == height) return;
    _heights[searching] = height;
    onChange();
  };

  /// The height to give the bar.
  double toolbarHeight({required bool searching, required bool filtered}) =>
      _heights[searching]?.ceilToDouble() ??
      (searching ? 112 : (filtered ? 160 : 148));
}
