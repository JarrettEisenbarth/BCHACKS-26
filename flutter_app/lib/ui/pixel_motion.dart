import 'package:flutter/widgets.dart';

/// Quantizes progress into [steps] discrete frames for a low-framerate,
/// sprite-like feel. `t = 0` and `t = 1` always map to exactly 0 and 1.
class SteppedCurve extends Curve {
  final int steps;
  final Curve base;

  const SteppedCurve(this.steps, {this.base = Curves.linear})
      : assert(steps > 0);

  @override
  double transformInternal(double t) {
    final v = base.transform(t);
    return (v * steps).floor() / steps;
  }
}

/// Shared motion defaults: 24 steps over 240ms ≈ 100 updates/s, so motion
/// is smooth on 60–120Hz screens while art-pixel snapping keeps edges crisp.
/// Drop [steps] (e.g. 4–6) for a deliberately choppy, sprite-like feel.
abstract final class PixelMotion {
  static const int steps = 24;
  static const Duration duration = Duration(milliseconds: 240);

  /// [duration], or zero when the OS asks for reduced motion.
  static Duration durationOf(BuildContext context, [Duration? d]) =>
      MediaQuery.disableAnimationsOf(context) ? Duration.zero : (d ?? duration);
}
