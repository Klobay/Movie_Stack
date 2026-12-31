import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'motion.dart';
import 'theme.dart';

class Bounce extends StatefulWidget {
  final VoidCallback? onTap, onLongPress;

  /// Read out by screen readers in place of what is inside.
  final String? label;
  final bool? selected;
  final Widget child;
  const Bounce({super.key, this.onTap, this.onLongPress, this.label, this.selected, required this.child});
  @override
  State<Bounce> createState() => _BounceState();
}

class _BounceState extends State<Bounce> {
  bool down = false;
  void _set(bool v) {
    if (mounted && down != v) setState(() => down = v);
  }

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        enabled: widget.onTap != null,
        selected: widget.selected,
        label: widget.label,
        excludeSemantics: widget.label != null,
        onTap: widget.label == null ? null : widget.onTap,
        onLongPress: widget.label == null ? null : widget.onLongPress,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: widget.onTap == null ? null : (_) => _set(true),
          onTapUp: (_) => _set(false),
          onTapCancel: () => _set(false),
          onTap: widget.onTap,
          onLongPress: widget.onLongPress,
          child: AnimatedScale(scale: down ? 0.95 : 1, duration: const Duration(milliseconds: 140), curve: Curves.easeOut, child: widget.child),
        ),
      );
}

class Entrance extends StatefulWidget {
  final int index;
  final Widget child;
  const Entrance({super.key, this.index = 0, required this.child});
  @override
  State<Entrance> createState() => _EntranceState();
}

class _EntranceState extends State<Entrance> with SingleTickerProviderStateMixin {
  late final int total = 420 + widget.index * 50;
  late final AnimationController c = AnimationController(vsync: this, duration: Duration(milliseconds: total));
  late final Animation<double> a = CurvedAnimation(parent: c, curve: Interval(widget.index * 50 / total, 1, curve: Curves.easeOutCubic));

  @override
  void initState() {
    super.initState();
    if (widget.index < 9) {
      c.forward();
    } else {
      c.value = 1;
    }
  }

  @override
  void dispose() {
    c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: a,
        child: widget.child,
        builder: (_, child) => Opacity(opacity: a.value, child: Transform.translate(offset: Offset(0, (1 - a.value) * 40), child: child)),
      );
}

/// The still gold and crimson glow behind the login screens.
class Ambient extends StatelessWidget {
  final Widget child;
  const Ambient({super.key, required this.child});
  @override
  Widget build(BuildContext context) => CustomPaint(painter: const _GlowPainter(), child: RepaintBoundary(child: child));
}

class _GlowPainter extends CustomPainter {
  const _GlowPainter();

  @override
  void paint(Canvas canvas, Size s) {
    final all = Offset.zero & s, w = s.width, h = s.height;
    canvas.drawRect(all, Paint()..color = C.bg);
    void glow(Offset center, double radius, Color color) =>
        canvas.drawRect(all, Paint()..shader = RadialGradient(colors: [color, color.withValues(alpha: 0)]).createShader(Rect.fromCircle(center: center, radius: radius)));
    glow(Offset(w * 0.375, h * 0.37), w * 0.52, C.gold.withValues(alpha: 0.10));
    glow(Offset(w * 0.785, h * 0.54), w * 0.5, C.crimson.withValues(alpha: 0.085));
    glow(Offset(w * 0.5, h * 1.01), w * 0.7, C.gold.withValues(alpha: 0.05));
  }

  @override
  bool shouldRepaint(_GlowPainter o) => false;
}

class StackMark extends StatelessWidget {
  final double width, height;
  const StackMark({super.key, this.width = 25, this.height = 28});
  @override
  Widget build(BuildContext context) => CustomPaint(size: Size(width, height), painter: _MarkPainter());
}

class _MarkPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size s) {
    final w = s.width, h = s.height;
    void layer(double top, double alpha) {
      final p = Path()
        ..moveTo(w / 2, top)
        ..lineTo(w - 1, top + h * 0.18)
        ..lineTo(w / 2, top + h * 0.36)
        ..lineTo(1, top + h * 0.18)
        ..close();
      canvas.drawPath(
          p,
          Paint()
            ..color = C.gold.withValues(alpha: alpha)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2
            ..strokeJoin = StrokeJoin.round);
    }

    layer(h * 0.56, 0.45);
    layer(h * 0.28, 0.75);
    layer(0, 1);
  }

  @override
  bool shouldRepaint(_MarkPainter o) => false;
}

class BrandBar extends StatelessWidget {
  final double height;
  const BrandBar({super.key, this.height = 64});
  @override
  Widget build(BuildContext context) => ConstrainedBox(
        constraints: BoxConstraints(minHeight: height),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 28),
          child: Row(children: [const StackMark(), const SizedBox(width: 10), Flexible(child: Text('MovieStack', maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(19, ls: -0.6)))]),
        ),
      );
}

class ScreenTitle extends StatelessWidget {
  final String text;
  const ScreenTitle(this.text, {super.key});
  @override
  Widget build(BuildContext context) => Text(text, style: ts(32, w: FontWeight.w700, ls: -1, h: 1.2));
}

class SectionLabel extends StatelessWidget {
  final String text;
  const SectionLabel(this.text, {super.key});
  @override
  Widget build(BuildContext context) => Text(text.toUpperCase(), style: ts(10, color: C.muted, w: FontWeight.w600, ls: 1.5, h: 1.4));
}

class PrimaryButton extends StatelessWidget {
  final String label;
  final VoidCallback? onTap;
  final bool busy;
  final Color color;
  final double height, fontSize;
  final FontWeight weight;
  final IconData? trailing;
  const PrimaryButton(this.label,
      {super.key, this.onTap, this.busy = false, this.color = C.gold, this.height = 56, this.fontSize = 16, this.weight = FontWeight.w700, this.trailing});

  @override
  Widget build(BuildContext context) => Bounce(
        onTap: busy ? null : onTap,
        child: Container(
          width: double.infinity,
          constraints: BoxConstraints(minHeight: height),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(18)),
          child: Stack(alignment: Alignment.center, children: [
            if (busy)
              const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2, color: C.onGold))
            else
              Text(label, textAlign: TextAlign.center, style: ts(fontSize, color: C.onGold, w: weight)),
            if (trailing != null && !busy) Positioned(right: 21, child: Icon(trailing, size: 19, color: C.onGold)),
          ]),
        ),
      );
}

class OutlineBtn extends StatelessWidget {
  final String label;
  final VoidCallback? onTap;
  final IconData? icon;
  final Widget? leading;
  final Color color, border, background;
  final double height, radius, fontSize, iconSize;
  final FontWeight weight;
  const OutlineBtn(this.label,
      {super.key,
      this.onTap,
      this.icon,
      this.leading,
      this.color = C.ink,
      this.border = C.line,
      this.background = Colors.transparent,
      this.height = 48,
      this.radius = 14,
      this.fontSize = 14,
      this.iconSize = 17,
      this.weight = FontWeight.w500});

  @override
  Widget build(BuildContext context) => Bounce(
        onTap: onTap,
        child: Opacity(
          opacity: onTap == null ? 0.5 : 1,
          child: Container(
            width: double.infinity,
            constraints: BoxConstraints(minHeight: height),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            decoration: BoxDecoration(color: background, borderRadius: BorderRadius.circular(radius), border: Border.all(color: border)),
            child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              if (leading != null) ...[leading!, const SizedBox(width: 12)],
              if (icon != null) ...[Icon(icon, size: iconSize, color: color), const SizedBox(width: 8)],
              Flexible(child: Text(label, textAlign: TextAlign.center, style: ts(fontSize, color: color, w: weight))),
            ]),
          ),
        ),
      );
}

class FormBox extends StatefulWidget {
  final String label, hint;
  final TextEditingController controller;
  final bool obscure, readOnly;
  final TextInputType? keyboardType;
  final TextInputAction action;
  final ValueChanged<String>? onSubmitted;
  final double labelSize;
  const FormBox(this.label, this.hint, this.controller,
      {super.key, this.obscure = false, this.readOnly = false, this.keyboardType, this.action = TextInputAction.next, this.onSubmitted, this.labelSize = 14});
  @override
  State<FormBox> createState() => _FormBoxState();
}

class _FormBoxState extends State<FormBox> {
  final focus = FocusNode();
  bool focused = false;
  @override
  void initState() {
    super.initState();
    focus.addListener(() => setState(() => focused = focus.hasFocus));
  }

  @override
  void dispose() {
    focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(widget.label, style: ts(widget.labelSize, w: FontWeight.w500)),
        const SizedBox(height: 10),
        AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          constraints: const BoxConstraints(minHeight: 56),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          alignment: Alignment.centerLeft,
          decoration: BoxDecoration(color: C.card, borderRadius: BorderRadius.circular(14), border: Border.all(color: focused ? C.gold : C.line)),
          child: TextField(
            controller: widget.controller,
            focusNode: focus,
            obscureText: widget.obscure,
            readOnly: widget.readOnly,
            keyboardType: widget.keyboardType,
            textInputAction: widget.action,
            onSubmitted: widget.onSubmitted,
            cursorColor: C.gold,
            style: ts(15),
            decoration: InputDecoration.collapsed(hintText: widget.hint, hintStyle: ts(15, color: C.muted)),
          ),
        ),
      ]);
}

class SearchBox extends StatefulWidget {
  final TextEditingController controller;
  final String hint;
  final ValueChanged<String>? onChanged, onSubmitted;
  final bool autofocus;
  const SearchBox(this.controller, this.hint, {super.key, this.onChanged, this.onSubmitted, this.autofocus = false});
  @override
  State<SearchBox> createState() => _SearchBoxState();
}

class _SearchBoxState extends State<SearchBox> {
  final focus = FocusNode();
  bool focused = false;
  @override
  void initState() {
    super.initState();
    focus.addListener(() => setState(() => focused = focus.hasFocus));
    widget.controller.addListener(_text);
  }

  void _text() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    widget.controller.removeListener(_text);
    focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        constraints: const BoxConstraints(minHeight: 50),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        decoration: BoxDecoration(color: const Color(0x24FFFFFF), borderRadius: BorderRadius.circular(25), border: Border.all(color: focused ? C.gold : const Color(0x1FFFFFFF))),
        child: Row(children: [
          const Icon(Icons.search_rounded, size: 21, color: C.ink2),
          const SizedBox(width: 10),
          Expanded(
            child: TextField(
              controller: widget.controller,
              focusNode: focus,
              textInputAction: TextInputAction.search,
              onChanged: widget.onChanged,
              onSubmitted: widget.onSubmitted,
              cursorColor: C.gold,
              autofocus: widget.autofocus,
              style: ts(16),
              decoration: InputDecoration.collapsed(hintText: widget.hint, hintStyle: ts(16, color: C.ink2)),
            ),
          ),
          if (widget.controller.text.isNotEmpty)
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () {
                widget.controller.clear();
                widget.onChanged?.call('');
              },
              child: const SizedBox.square(dimension: 42, child: Icon(Icons.close_rounded, size: 20, color: C.ink2, semanticLabel: 'Clear search')),
            ),
        ]),
      );
}

class ChipPill extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;
  const ChipPill(this.label, this.selected, this.onTap, {super.key});
  @override
  Widget build(BuildContext context) => Bounce(
        onTap: onTap,
        selected: selected,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOut,
          constraints: const BoxConstraints(minHeight: 44),
          padding: const EdgeInsets.symmetric(horizontal: 17, vertical: 8),
          decoration: BoxDecoration(color: selected ? C.ink : const Color(0x1FFFFFFF), borderRadius: BorderRadius.circular(100)),
          child: Align(widthFactor: 1, heightFactor: 1, child: Text(label, style: ts(14, color: selected ? C.onGold : C.ink, w: FontWeight.w600))),
        ),
      );
}

String sized(String url, int px) {
  if (!url.contains('image.tmdb.org/t/p/w500')) return url;
  final w = px <= 200 ? 'w185' : (px <= 420 ? 'w342' : (px <= 600 ? 'w500' : 'w780'));
  return url.replaceFirst('/t/p/w500', '/t/p/$w');
}

class Cover extends StatelessWidget {
  final String? url;
  final double radius;
  final int px;
  final Alignment alignment;
  const Cover(this.url, {super.key, this.radius = 14, this.px = 342, this.alignment = const Alignment(0, -0.5)});
  @override
  Widget build(BuildContext context) {
    const placeholder = ColoredBox(color: C.card, child: Center(child: Icon(Icons.movie_outlined, color: C.muted, size: 30)));
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: url == null || url!.isEmpty
          ? placeholder
          : Image(
              image: posterProvider(url!, px),
              fit: BoxFit.cover,
              alignment: alignment,
              gaplessPlayback: true,
              excludeFromSemantics: true,
              errorBuilder: (_, __, ___) => placeholder,
              frameBuilder: (_, child, frame, sync) => sync
                  ? child
                  : Stack(fit: StackFit.expand, children: [
                      const ColoredBox(color: C.card),
                      AnimatedOpacity(opacity: frame == null ? 0 : 1, duration: const Duration(milliseconds: 300), child: SizedBox.expand(child: child)),
                    ])),
    );
  }
}

class Shimmer extends StatefulWidget {
  final double? width, height;
  final double radius;
  const Shimmer({super.key, this.width, this.height, this.radius = 12});
  @override
  State<Shimmer> createState() => _ShimmerState();
}

class _SlideGradient extends GradientTransform {
  final double p;
  const _SlideGradient(this.p);
  @override
  Matrix4? transform(Rect bounds, {TextDirection? textDirection}) => Matrix4.translationValues(bounds.width * p, 0, 0);
}

class _ShimmerState extends State<Shimmer> with SingleTickerProviderStateMixin {
  late final AnimationController c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1300))..repeat();
  @override
  void dispose() {
    c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: c,
        builder: (_, __) => Container(
          width: widget.width,
          height: widget.height,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(widget.radius),
            gradient: LinearGradient(colors: const [C.card, Color(0xFF2B2526), C.card], stops: const [0.25, 0.5, 0.75], transform: _SlideGradient(-1 + 2 * c.value)),
          ),
        ),
      );
}

/// Grey posters shown while the real ones load.
class SkeletonGrid extends StatelessWidget {
  const SkeletonGrid({super.key});
  @override
  Widget build(BuildContext context) => SliverPadding(
        padding: const EdgeInsets.symmetric(horizontal: 20),
        sliver: SliverGrid.count(crossAxisCount: 3, crossAxisSpacing: 10, mainAxisSpacing: 10, childAspectRatio: 2 / 3, children: [for (var i = 0; i < 12; i++) const Shimmer(radius: 14)]),
      );
}

class EmptyState extends StatelessWidget {
  final IconData icon;
  final String title, detail;
  final Widget? action;
  const EmptyState(this.icon, this.title, this.detail, {super.key, this.action});
  @override
  Widget build(BuildContext context) => Entrance(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 36, vertical: 36),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Container(width: 72, height: 72, decoration: const BoxDecoration(color: C.goldDeep, shape: BoxShape.circle), child: Icon(icon, size: 32, color: C.gold)),
            const SizedBox(height: 16),
            Text(title, textAlign: TextAlign.center, style: ts(20, w: FontWeight.w600)),
            const SizedBox(height: 12),
            Text(detail, textAlign: TextAlign.center, style: ts(14, color: C.muted, h: 22 / 14)),
            if (action != null) ...[const SizedBox(height: 20), action!],
          ]),
        ),
      );
}

class GoogleMark extends StatelessWidget {
  final double size;
  const GoogleMark({super.key, this.size = 20});
  @override
  Widget build(BuildContext context) => CustomPaint(size: Size(size, size), painter: _GooglePainter());
}

class _GooglePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size s) {
    final stroke = s.width * 0.19;
    final rect = Rect.fromLTWH(stroke / 2, stroke / 2, s.width - stroke, s.height - stroke);
    Paint paint(Color c) => Paint()
      ..color = c
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke;
    double rad(double d) => d * math.pi / 180;
    canvas.drawArc(rect, rad(135), rad(90), false, paint(const Color(0xFFFBBC05)));
    canvas.drawArc(rect, rad(225), rad(80), false, paint(const Color(0xFFEA4335)));
    canvas.drawArc(rect, rad(45), rad(90), false, paint(const Color(0xFF34A853)));
    canvas.drawArc(rect, rad(-30), rad(75), false, paint(const Color(0xFF4285F4)));
    canvas.drawLine(Offset(s.width / 2, s.height / 2), Offset(s.width - stroke / 2, s.height / 2), paint(const Color(0xFF4285F4)));
  }

  @override
  bool shouldRepaint(_GooglePainter o) => false;
}

Route<T> slideRoute<T>(Widget page) => PageRouteBuilder<T>(
      pageBuilder: (_, __, ___) => page,
      transitionDuration: const Duration(milliseconds: 320),
      reverseTransitionDuration: const Duration(milliseconds: 260),
      transitionsBuilder: (_, a, __, child) {
        final c = CurvedAnimation(parent: a, curve: Curves.easeOutCubic);
        return FadeTransition(opacity: c, child: SlideTransition(position: Tween(begin: const Offset(0.06, 0), end: Offset.zero).animate(c), child: child));
      },
    );

void toast(BuildContext c, String m, {bool error = false, VoidCallback? undo}) => ScaffoldMessenger.of(c)
  ..hideCurrentSnackBar()
  ..showSnackBar(SnackBar(
    content: Text(m, style: ts(14, color: error ? C.danger : C.ink)),
    duration: Duration(seconds: undo == null ? 3 : 5),
    persist: false,
    action: undo == null ? null : SnackBarAction(label: 'Undo', textColor: C.gold, onPressed: undo),
  ));

Future<bool> confirm(BuildContext c, String title, String body, String action, {bool danger = false}) async {
  final ok = await showDialog<bool>(
    context: c,
    builder: (d) => AlertDialog(
      title: Text(title),
      content: Text(body),
      actions: [
        TextButton(onPressed: () => Navigator.pop(d, false), child: Text('Cancel', style: ts(14, color: C.ink2, w: FontWeight.w600))),
        TextButton(onPressed: () => Navigator.pop(d, true), child: Text(action, style: ts(14, color: danger ? C.danger : C.gold, w: FontWeight.w700))),
      ],
    ),
  );
  return ok == true;
}
