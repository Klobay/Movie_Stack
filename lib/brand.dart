import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'theme.dart';

/// The logo: two posters with a play button hanging between them, spelling M.
/// Drawn in a 256 square, the same as android/app/src/main/res/drawable/ic_mark.xml.
Path _bar(double left) => Path()..addRRect(RRect.fromLTRBR(left, 44, left + 46, 212, const Radius.circular(12)));

Path _play() => Path()
  ..moveTo(85.31, 55.38)
  ..arcToPoint(const Offset(92.56, 44), radius: const Radius.circular(8))
  ..lineTo(163.44, 44)
  ..arcToPoint(const Offset(170.69, 55.38), radius: const Radius.circular(8))
  ..lineTo(137.06, 127.5)
  ..arcToPoint(const Offset(118.94, 127.5), radius: const Radius.circular(10))
  ..close();

const _playCenter = Offset(128, 78);

class Mark extends StatelessWidget {
  final double size;
  const Mark({super.key, this.size = 40});
  @override
  Widget build(BuildContext context) => CustomPaint(size: Size.square(size), painter: const _MarkPainter());
}

class _MarkPainter extends CustomPainter {
  const _MarkPainter();
  @override
  void paint(Canvas canvas, Size s) {
    canvas.scale(s.width / 256);
    final gold = Paint()..color = C.gold;
    canvas
      ..drawPath(_bar(24), gold)
      ..drawPath(_bar(186), gold)
      ..drawPath(_play(), gold);
  }

  @override
  bool shouldRepaint(_MarkPainter o) => false;
}

/// Opens the app. The logo is already on screen from Android's own launch screen, in the same
/// place and size. Its play button turns to face forward, then grows until the app shows through it.
class Opening extends StatefulWidget {
  final Future<void> ready;
  final WidgetBuilder builder;
  const Opening({super.key, required this.ready, required this.builder});
  @override
  State<Opening> createState() => _OpeningState();
}

class _OpeningState extends State<Opening> with SingleTickerProviderStateMixin {
  late final c = AnimationController(vsync: this, duration: const Duration(milliseconds: 950));
  bool ready = false, open = false;

  @override
  void initState() {
    super.initState();
    widget.ready.whenComplete(() async {
      if (!mounted) return;
      setState(() => ready = true);
      // Lets the first screen finish drawing underneath, so the animation has the phone to itself.
      await Future<void>.delayed(const Duration(milliseconds: 260));
      if (!mounted) return;
      if (!MediaQuery.disableAnimationsOf(context)) await c.forward().orCancel.catchError((Object _) {});
      if (mounted) setState(() => open = true);
    });
  }

  @override
  void dispose() {
    c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Stack(fit: StackFit.expand, children: [
        if (ready) KeyedSubtree(key: const ValueKey('app'), child: Builder(builder: widget.builder)),
        if (!open) AbsorbPointer(child: RepaintBoundary(child: CustomPaint(size: Size.infinite, painter: OpeningPainter(c)))),
      ]);
}

class OpeningPainter extends CustomPainter {
  final Animation<double> t;
  OpeningPainter(this.t) : super(repaint: t);

  /// 208 of the 256 units are 110 wide, the same as in Android's launch screen.
  static const _scale = 110 / 208;

  @override
  void paint(Canvas canvas, Size s) {
    double part(double a, double b, Curve c) => Interval(a, b, curve: c).transform(t.value);
    final turn = part(0.02, 0.42, Curves.easeInOutCubic), grow = part(0.40, 1, Curves.easeInQuart), fade = part(0.55, 0.85, Curves.easeOut);
    final middle = s.center(Offset.zero);

    // The play button moves to the middle while it turns.
    final center = Offset.lerp(_playCenter, const Offset(128, 128), turn)!;
    final size = _scale * (1 + 0.25 * turn + grow * s.longestSide / 14);
    final m = Matrix4.translationValues(middle.dx + (center.dx - 128) * _scale, middle.dy + (center.dy - 128) * _scale, 0)
      ..rotateZ(-math.pi / 2 * turn)
      ..scaleByDouble(size, size, 1, 1)
      ..translateByDouble(-_playCenter.dx, -_playCenter.dy, 0, 1);
    final play = _play().transform(m.storage);

    final ink = Path()..addRect(Offset.zero & s);
    canvas.drawPath(fade == 0 ? ink : Path.combine(PathOperation.difference, ink, play), Paint()..color = C.bg);
    canvas.drawPath(play, Paint()..color = C.gold.withValues(alpha: 1 - fade));

    if (turn < 1) {
      final away = 150 * turn, gold = Paint()..color = C.gold.withValues(alpha: (1 - turn * 1.4).clamp(0, 1));
      canvas
        ..translate(middle.dx, middle.dy)
        ..scale(_scale)
        ..translate(-128, -128)
        ..drawPath(_bar(24).shift(Offset(-away, 0)), gold)
        ..drawPath(_bar(186).shift(Offset(away, 0)), gold);
    }
  }

  @override
  bool shouldRepaint(OpeningPainter o) => false;
}
