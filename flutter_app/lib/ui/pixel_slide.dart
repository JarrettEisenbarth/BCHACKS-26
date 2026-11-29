import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

import 'pixel_motion.dart';
import 'pixel_theme.dart';

/// Screen edge a panel or page slides in from.
enum PixelEdge { left, right, top, bottom }

/// Offsets [child] off its [edge] by `(1 - progress)` of its own size,
/// snapped to whole art pixels. `progress = 1` is fully in place.
///
/// Paint/hit-test only: layout is unaffected, so it's cheap to animate.
class PixelSlide extends SingleChildRenderObjectWidget {
  final double progress;
  final PixelEdge edge;

  /// Snap grid in logical pixels (usually `PixelScale.of(context).unit`).
  final double unit;

  const PixelSlide({
    super.key,
    required this.progress,
    required this.edge,
    required this.unit,
    super.child,
  });

  @override
  RenderPixelSlide createRenderObject(BuildContext context) =>
      RenderPixelSlide(progress: progress, edge: edge, unit: unit);

  @override
  void updateRenderObject(BuildContext context, RenderPixelSlide renderObject) {
    renderObject
      ..progress = progress
      ..edge = edge
      ..unit = unit;
  }
}

class RenderPixelSlide extends RenderProxyBox {
  RenderPixelSlide({
    required double progress,
    required PixelEdge edge,
    required double unit,
  })  : _progress = progress,
        _edge = edge,
        _unit = unit;

  double _progress;
  set progress(double v) {
    if (v == _progress) return;
    _progress = v;
    markNeedsPaint();
  }

  PixelEdge _edge;
  set edge(PixelEdge v) {
    if (v == _edge) return;
    _edge = v;
    markNeedsPaint();
  }

  double _unit;
  set unit(double v) {
    if (v == _unit) return;
    _unit = v;
    markNeedsPaint();
  }

  /// Current snapped offset of the child.
  Offset get delta {
    double snapped(double extent) {
      final raw = extent * (1 - _progress.clamp(0.0, 1.0));
      return _unit > 0 ? (raw / _unit).roundToDouble() * _unit : raw;
    }

    return switch (_edge) {
      PixelEdge.left => Offset(-snapped(size.width), 0),
      PixelEdge.right => Offset(snapped(size.width), 0),
      PixelEdge.top => Offset(0, -snapped(size.height)),
      PixelEdge.bottom => Offset(0, snapped(size.height)),
    };
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    if (child != null && _progress > 0) {
      context.paintChild(child!, offset + delta);
    }
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) {
    if (_progress <= 0) return false;
    return result.addWithPaintOffset(
      offset: delta,
      position: position,
      hitTest: (result, transformed) =>
          super.hitTestChildren(result, position: transformed),
    );
  }

  @override
  void applyPaintTransform(RenderBox child, Matrix4 transform) {
    final d = delta;
    transform.translateByDouble(d.dx, d.dy, 0, 1);
  }
}

/// A panel pinned to [edge] that slides in/out in stepped, grid-snapped
/// frames when [open] changes. Put it in a full-screen `Stack`.
///
/// Child state is kept while closed (offstage), so drawers keep scroll
/// position and inputs between openings.
class PixelSlidePanel extends StatefulWidget {
  final bool open;
  final PixelEdge edge;
  final Widget child;

  /// Panel size along the slide axis (logical px); `null` = child's size.
  final double? extent;

  /// Called when the scrim is tapped.
  final VoidCallback? onDismiss;
  final bool scrim;
  final int steps;
  final Duration duration;

  const PixelSlidePanel({
    super.key,
    required this.open,
    required this.edge,
    required this.child,
    this.extent,
    this.onDismiss,
    this.scrim = true,
    this.steps = PixelMotion.steps,
    this.duration = PixelMotion.duration,
  });

  @override
  State<PixelSlidePanel> createState() => _PixelSlidePanelState();
}

class _PixelSlidePanelState extends State<PixelSlidePanel>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    value: widget.open ? 1 : 0,
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _controller.duration = PixelMotion.durationOf(context, widget.duration);
  }

  @override
  void didUpdateWidget(PixelSlidePanel old) {
    super.didUpdateWidget(old);
    _controller.duration = PixelMotion.durationOf(context, widget.duration);
    if (widget.open != old.open) {
      widget.open ? _controller.forward() : _controller.reverse();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final unit = PixelScale.of(context).unit;
    final curve = SteppedCurve(widget.steps);
    final extent = widget.extent;
    final horizontal =
        widget.edge == PixelEdge.left || widget.edge == PixelEdge.right;

    final panel = Positioned(
      left: widget.edge == PixelEdge.right ? null : 0,
      right: widget.edge == PixelEdge.left ? null : 0,
      top: widget.edge == PixelEdge.bottom ? null : 0,
      bottom: widget.edge == PixelEdge.top ? null : 0,
      width: horizontal ? extent : null,
      height: horizontal ? null : extent,
      child: AnimatedBuilder(
        animation: _controller,
        child: widget.child,
        builder: (context, child) => Offstage(
          offstage: _controller.value == 0,
          child: PixelSlide(
            progress: curve.transform(_controller.value),
            edge: widget.edge,
            unit: unit,
            child: child,
          ),
        ),
      ),
    );

    return Stack(
      children: [
        if (widget.scrim)
          Positioned.fill(
            child: AnimatedBuilder(
              animation: _controller,
              builder: (context, _) {
                final v = curve.transform(_controller.value);
                if (v == 0) return const SizedBox.shrink();
                return GestureDetector(
                  key: const Key('pixel_panel_scrim'),
                  behavior: HitTestBehavior.opaque,
                  onTap: widget.open ? widget.onDismiss : null,
                  child: ColoredBox(
                    color: PixelPalette.scrim.withValues(alpha: 0.45 * v),
                  ),
                );
              },
            ),
          ),
        panel,
      ],
    );
  }
}

/// Page route that slides the new page in from [from] with stepped,
/// grid-snapped motion (instead of Material's smooth transitions).
class PixelSlideRoute<T> extends PageRouteBuilder<T> {
  PixelSlideRoute({
    required WidgetBuilder builder,
    PixelEdge from = PixelEdge.right,
    int steps = PixelMotion.steps,
    Duration duration = PixelMotion.duration,
    super.settings,
  }) : super(
          transitionDuration: duration,
          reverseTransitionDuration: duration,
          pageBuilder: (context, _, __) => builder(context),
          transitionsBuilder: (context, animation, _, child) {
            final curve = SteppedCurve(steps);
            final unit = PixelScale.of(context).unit;
            return AnimatedBuilder(
              animation: animation,
              child: child,
              builder: (context, child) => PixelSlide(
                progress: curve.transform(animation.value),
                edge: from,
                unit: unit,
                child: child,
              ),
            );
          },
        );
}
