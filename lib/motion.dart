import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'models.dart';
import 'store.dart';
import 'theme.dart';
import 'widgets.dart';

/// Where posters come from. Tests replace it so they need no network.
ImageProvider Function(String url, int px) posterProvider = (url, px) => ResizeImage(CachedNetworkImageProvider(sized(url, px)), width: px);

/// A poster from TMDB, or one of the few that come with the app.
ImageProvider posterImage(String url, int px) => url.startsWith('assets/') ? ResizeImage(AssetImage(url), width: px) : posterProvider(url, px);

/// Rebuilds when the library changes, but only while it is on screen. A hidden tab, or a page
/// under another page, catches up when it comes back.
class StoreBuilder extends StatefulWidget {
  final WidgetBuilder builder;
  const StoreBuilder(this.builder, {super.key});
  @override
  State<StoreBuilder> createState() => _StoreBuilderState();
}

class _StoreBuilderState extends State<StoreBuilder> {
  bool shown = true;
  Widget? last;

  @override
  void initState() {
    super.initState();
    store.addListener(_changed);
  }

  @override
  void dispose() {
    store.removeListener(_changed);
    super.dispose();
  }

  void _changed() {
    if (shown && mounted) setState(() => last = null);
    if (!shown) last = null;
  }

  @override
  void didUpdateWidget(StoreBuilder old) {
    super.didUpdateWidget(old);
    last = null;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final now = TickerMode.valuesOf(context).enabled;
    // Coming back into view does not need a rebuild unless something changed meanwhile.
    if (now == shown) last = null;
    shown = now;
  }

  @override
  Widget build(BuildContext context) => last ??= widget.builder(context);
}

/// The poster's colours, blurred, behind the top of a screen. Cross-fades when the poster changes.
///
/// The blur is drawn once into a tiny picture and then stretched, so it costs nothing while
/// scrolling, unlike a live blur of this size.
class PosterGlow extends StatefulWidget {
  final String? url;
  final double strength;
  const PosterGlow(this.url, {super.key, this.strength = 0.62});
  @override
  State<PosterGlow> createState() => _PosterGlowState();
}

class _PosterGlowState extends State<PosterGlow> {
  static final _done = <String, ui.Image>{};
  ui.Image? image;
  String? shown;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _show();
  }

  @override
  void didUpdateWidget(PosterGlow old) {
    super.didUpdateWidget(old);
    if (old.url != widget.url) _show();
  }

  void _show() {
    final url = widget.url;
    if (url == null || url == shown) return;
    shown = url;
    if (_done[url] case final ready?) {
      image = ready;
      return;
    }
    final stream = posterImage(url, 185).resolve(createLocalImageConfiguration(context));
    late final ImageStreamListener l;
    l = ImageStreamListener((info, _) async {
      stream.removeListener(l);
      final small = await _blur(info.image);
      info.dispose();
      if (_done.length > 60) _done.remove(_done.keys.first);
      _done[url] = small;
      if (mounted && shown == url) setState(() => image = small);
    }, onError: (_, __) => stream.removeListener(l));
    stream.addListener(l);
  }

  static Future<ui.Image> _blur(ui.Image src) async {
    const box = Rect.fromLTWH(0, 0, 60, 90);
    final rec = ui.PictureRecorder(), canvas = Canvas(rec, box);
    canvas.saveLayer(box, Paint()..imageFilter = ui.ImageFilter.blur(sigmaX: 9, sigmaY: 9, tileMode: TileMode.clamp));
    canvas.drawImageRect(src, Rect.fromLTWH(0, 0, src.width.toDouble(), src.height.toDouble()), box, Paint()..filterQuality = FilterQuality.medium);
    canvas.restore();
    final pic = rec.endRecording();
    final out = await pic.toImage(60, 90);
    pic.dispose();
    return out;
  }

  @override
  Widget build(BuildContext context) => IgnorePointer(
        child: RepaintBoundary(
          child: Stack(fit: StackFit.expand, children: [
            const ColoredBox(color: C.bg),
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 450),
              layoutBuilder: (now, before) => Stack(fit: StackFit.expand, children: [...before, if (now != null) now]),
              child: image == null ? const SizedBox.expand() : RawImage(key: ValueKey(shown), image: image, fit: BoxFit.cover, filterQuality: FilterQuality.medium, opacity: AlwaysStoppedAnimation(widget.strength)),
            ),
            const DecoratedBox(
              decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0x330E0C0D), Color(0x990E0C0D), C.bg], stops: [0, 0.5, 1])),
            ),
          ]),
        ),
      );
}

/// The bars share one blur, so a frame never pays for two.
const barBlur = 14.0;

/// Frosted glass: whatever is behind it shows through, blurred.
class Glass extends StatelessWidget {
  final Widget child;
  final double radius, blur;
  final Color color;
  final bool border;
  const Glass({super.key, required this.child, this.radius = 26, this.blur = barBlur, this.color = const Color(0x9E302A2B), this.border = true});
  @override
  Widget build(BuildContext context) => ClipRRect(
        borderRadius: BorderRadius.circular(radius),
        child: BackdropFilter.grouped(
          filter: ui.ImageFilter.blur(sigmaX: blur, sigmaY: blur),
          child: DecoratedBox(
            decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(radius), border: border ? Border.all(color: const Color(0x24FFFFFF), width: 0.6) : null),
            child: child,
          ),
        ),
      );
}

class GlassButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool active;
  const GlassButton(this.icon, this.label, this.onTap, {super.key, this.active = false});
  @override
  Widget build(BuildContext context) => Bounce(
        onTap: onTap,
        label: label,
        child: Container(
          width: 46,
          height: 46,
          decoration: BoxDecoration(color: active ? C.gold : const Color(0xA62A2425), shape: BoxShape.circle),
          child: Icon(icon, size: 22, color: active ? C.onGold : C.ink),
        ),
      );
}

/// A scrolling screen whose large title shrinks into a bar that blurs what passes under it.
class BlurPage extends StatefulWidget {
  final String title;
  final List<Widget> actions;
  final List<Widget> slivers;
  final String? glow;

  /// Used in place of [glow] when the poster changes while the page stays the same.
  final ValueListenable<String?>? glowOf;
  final Future<void> Function()? onRefresh;
  final VoidCallback? onNearEnd;
  final bool back;
  const BlurPage(this.title, {super.key, this.actions = const [], required this.slivers, this.glow, this.glowOf, this.onRefresh, this.onNearEnd, this.back = false});
  @override
  State<BlurPage> createState() => _BlurPageState();
}

class _BlurPageState extends State<BlurPage> {
  final offset = ValueNotifier<double>(0);
  @override
  void dispose() {
    offset.dispose();
    super.dispose();
  }

  bool _scrolled(ScrollNotification n) {
    if (n.metrics.axis != Axis.vertical || n.depth != 0) return false;
    offset.value = n.metrics.pixels;
    if (n.metrics.extentAfter < 900) widget.onNearEnd?.call();
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top, bottom = MediaQuery.paddingOf(context).bottom;
    Widget list = CustomScrollView(physics: const AlwaysScrollableScrollPhysics(), slivers: [
      SliverToBoxAdapter(
        child: Padding(
          padding: EdgeInsets.fromLTRB(widget.back ? 74 : 20, top + 12, 20 + widget.actions.length * 54, 14),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 46),
            child: Align(
              alignment: Alignment.centerLeft,
              child: ValueListenableBuilder(
                valueListenable: offset,
                builder: (_, v, child) => Opacity(opacity: (1 - v / 40).clamp(0, 1), child: child),
                child: Semantics(header: true, child: Text(widget.title, style: ts(widget.back ? 26 : 32, w: FontWeight.w700, ls: -1, h: 1.15))),
              ),
            ),
          ),
        ),
      ),
      ...widget.slivers,
      SliverToBoxAdapter(child: SizedBox(height: bottom + 28)),
    ]);
    if (widget.onRefresh != null) {
      list = RefreshIndicator(color: C.gold, backgroundColor: C.card, edgeOffset: top + 60, onRefresh: widget.onRefresh!, child: list);
    }
    return Stack(children: [
      Positioned(left: 0, right: 0, top: 0, height: MediaQuery.sizeOf(context).height * 0.62, child: widget.glowOf == null ? PosterGlow(widget.glow) : ValueListenableBuilder(valueListenable: widget.glowOf!, builder: (_, url, __) => PosterGlow(url))),
      Positioned.fill(child: NotificationListener<ScrollNotification>(onNotification: _scrolled, child: list)),
      Positioned(left: 0, right: 0, top: 0, child: BlurBar(widget.title, offset)),
      if (widget.back) Positioned(left: 16, top: top + 12 - 4, child: GlassButton(Icons.arrow_back_rounded, 'Back', () => Navigator.pop(context))),
      Positioned(
        right: 20,
        top: top + 8,
        child: Row(children: [for (final a in widget.actions) Padding(padding: const EdgeInsets.only(left: 8), child: a)]),
      ),
    ]);
  }
}

/// The bar at the top that fades in once the page has scrolled past [from], blurring what goes under it.
class BlurBar extends StatelessWidget {
  final String title;
  final ValueNotifier<double> offset;
  final double from, side;
  const BlurBar(this.title, this.offset, {super.key, this.from = 8, this.side = 20});
  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
        valueListenable: offset,
        builder: (_, v, child) {
          final t = ((v - from) / 36).clamp(0.0, 1.0);
          if (t == 0) return const SizedBox.shrink();
          return IgnorePointer(
            child: ClipRect(
              child: BackdropFilter.grouped(
                filter: ui.ImageFilter.blur(sigmaX: barBlur, sigmaY: barBlur),
                child: DecoratedBox(
                  decoration: BoxDecoration(color: C.bg.withValues(alpha: 0.55 * t), border: Border(bottom: BorderSide(color: Colors.white.withValues(alpha: 0.08 * t), width: 0.6))),
                  child: Opacity(opacity: t, child: child),
                ),
              ),
            ),
          );
        },
        child: Padding(
          padding: EdgeInsets.fromLTRB(side, MediaQuery.paddingOf(context).top, side, 0),
          child: SizedBox(
            height: 62,
            child: ExcludeSemantics(
              child: Center(child: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, textScaler: MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.4), style: ts(17, w: FontWeight.w600, ls: -0.3))),
            ),
          ),
        ),
      );
}

/// How far the open sheet has come up, 0 to 1. The screen behind shrinks by it.
final _sheetUp = ValueNotifier<double>(0);

/// How far the screen behind a sheet or menu has blurred, 0 to 1.
final _veil = ValueNotifier<double>(0);

/// Wrap a screen in this so that it blurs, and steps back, when a sheet or menu opens over it.
///
/// The blur is one small picture of the screen, taken as the sheet opens, that fades in.
/// Blurring the live screen again for each frame is what makes sheets stutter on phones.
class Recede extends StatefulWidget {
  final Widget child;
  const Recede({super.key, required this.child});
  @override
  State<Recede> createState() => _RecedeState();
}

class _RecedeState extends State<Recede> {
  static final _all = <_RecedeState>[];
  final _screen = GlobalKey();
  ui.Image? soft;

  static void freeze() => _all.where((r) => r.mounted && (ModalRoute.of(r.context)?.isActive ?? true)).lastOrNull?._freeze();

  void _freeze() {
    try {
      final box = _screen.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final small = box.toImageSync(pixelRatio: 0.25);
      // Whole pixels only: a half-covered last column would let the sharp screen show at the edge.
      final area = Offset.zero & Size((box.size.width * 0.25).floorToDouble(), (box.size.height * 0.25).floorToDouble());
      final rec = ui.PictureRecorder();
      Canvas(rec, area)
        ..drawColor(C.bg, BlendMode.src)
        ..drawImageRect(small, area, area, Paint()..imageFilter = ui.ImageFilter.blur(sigmaX: 4, sigmaY: 4, tileMode: TileMode.clamp));
      final pic = rec.endRecording();
      final done = pic.toImageSync(area.width.toInt(), area.height.toInt());
      pic.dispose();
      small.dispose();
      soft?.dispose();
      setState(() => soft = done);
    } catch (e) {
      debugPrint('motion: no blur this time ($e)');
    }
  }

  void _veiled() {
    if (_veil.value != 0 || soft == null || !mounted) return;
    final old = soft;
    setState(() => soft = null);
    WidgetsBinding.instance.addPostFrameCallback((_) => old?.dispose());
  }

  @override
  void initState() {
    super.initState();
    _all.add(this);
    _veil.addListener(_veiled);
  }

  @override
  void dispose() {
    _all.remove(this);
    _veil.removeListener(_veiled);
    soft?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ColoredBox(
        color: Colors.black,
        child: ValueListenableBuilder(
          valueListenable: _sheetUp,
          child: Stack(fit: StackFit.expand, children: [
            RepaintBoundary(key: _screen, child: widget.child),
            if (soft != null)
              IgnorePointer(
                child: ValueListenableBuilder(
                  valueListenable: _veil,
                  // Faded through its colour: a new RawImage.opacity alone does not repaint.
                  builder: (_, v, __) => RawImage(image: soft, fit: BoxFit.fill, filterQuality: FilterQuality.low, color: Color.fromRGBO(255, 255, 255, v), colorBlendMode: BlendMode.modulate),
                ),
              ),
          ]),
          builder: (_, v, child) => Transform.scale(
            scale: 1 - 0.06 * v,
            child: ClipRRect(borderRadius: BorderRadius.circular(32 * v), clipBehavior: v == 0 ? Clip.none : Clip.antiAlias, child: child),
          ),
        ),
      );
}

/// A sheet that follows the finger, over a screen that blurs and shrinks with it.
class SheetRoute<T> extends PopupRoute<T> {
  final WidgetBuilder builder;
  SheetRoute(this.builder);

  double _height = 400;
  bool _dragged = false;

  @override
  Color? get barrierColor => null;
  @override
  bool get barrierDismissible => true;
  @override
  String get barrierLabel => 'Close';
  @override
  Duration get transitionDuration => const Duration(milliseconds: 320);
  @override
  Duration get reverseTransitionDuration => const Duration(milliseconds: 220);

  double get _shown => _dragged ? controller!.value : Curves.easeOutCubic.transform(controller!.value);

  @override
  AnimationController createAnimationController() => super.createAnimationController()..addListener(_report);

  void _report() => _sheetUp.value = _veil.value = _shown;

  @override
  void install() {
    _RecedeState.freeze();
    super.install();
  }

  @override
  void dispose() {
    _sheetUp.value = _veil.value = 0;
    super.dispose();
  }

  void _drag(DragUpdateDetails d) {
    if (!isActive) return;
    if (!_dragged) {
      // From here the sheet sits exactly where the finger puts it.
      final v = _shown;
      _dragged = true;
      controller!.value = v;
    }
    controller!.value -= d.delta.dy / _height;
  }

  void _release(DragEndDetails d) {
    if (!isActive || !_dragged) return;
    final v = d.velocity.pixelsPerSecond.dy;
    if (v > 700 || (v > -300 && controller!.value < 0.6)) {
      navigator?.pop();
    } else {
      controller!.animateTo(1, duration: const Duration(milliseconds: 260), curve: Curves.easeOutCubic);
    }
  }

  @override
  Widget buildPage(BuildContext context, Animation<double> animation, Animation<double> secondaryAnimation) => const SizedBox.shrink();

  @override
  Widget buildTransitions(BuildContext context, Animation<double> animation, Animation<double> secondaryAnimation, Widget child) => AnimatedBuilder(
        animation: animation,
        child: _Measure(
          (h) => _height = h,
          GestureDetector(
            onVerticalDragUpdate: _drag,
            onVerticalDragEnd: _release,
            child: Material(
              color: C.sheet,
              borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
              clipBehavior: Clip.antiAlias,
              child: SafeArea(
                top: false,
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Container(width: 38, height: 5, margin: const EdgeInsets.only(top: 10, bottom: 14), decoration: BoxDecoration(color: const Color(0xFF5B5253), borderRadius: BorderRadius.circular(3))),
                  Flexible(child: SingleChildScrollView(padding: const EdgeInsets.fromLTRB(20, 0, 20, 16), child: Builder(builder: builder))),
                ]),
              ),
            ),
          ),
        ),
        builder: (context, sheet) {
          final v = _shown;
          return Stack(children: [
            Positioned.fill(
              child: IgnorePointer(
                child: ColoredBox(color: Colors.black.withValues(alpha: 0.45 * v)),
              ),
            ),
            Align(
              alignment: Alignment.bottomCenter,
              child: FractionalTranslation(
                translation: Offset(0, 1 - v),
                child: Padding(
                  padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
                  child: ConstrainedBox(constraints: BoxConstraints(maxWidth: 560, maxHeight: MediaQuery.sizeOf(context).height * 0.86), child: sheet),
                ),
              ),
            ),
          ]);
        },
      );
}

class _Measure extends StatelessWidget {
  final ValueChanged<double> onHeight;
  final Widget child;
  const _Measure(this.onHeight, this.child);
  @override
  Widget build(BuildContext context) => NotificationListener<SizeChangedLayoutNotification>(
        child: LayoutBuilder(builder: (context, _) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (context.mounted) onHeight(math.max(120, context.size?.height ?? 400));
          });
          return child;
        }),
      );
}

Future<T?> showSheet<T>(BuildContext context, WidgetBuilder builder) => Navigator.of(context).push(SheetRoute<T>(builder));

class MenuAction {
  final IconData icon;
  final String label;
  final VoidCallback run;
  final bool danger, on;
  const MenuAction(this.icon, this.label, this.run, {this.danger = false, this.on = false});
}

/// Holding a poster lifts it off the page, blurs the rest and offers a short menu.
class LiftMenu extends PopupRoute<void> {
  final Rect from;
  final String? poster;
  final String title;
  final List<MenuAction> actions;
  LiftMenu(this.from, this.poster, this.title, this.actions);

  @override
  Color? get barrierColor => null;
  @override
  bool get barrierDismissible => true;
  @override
  String get barrierLabel => 'Close menu';
  @override
  Duration get transitionDuration => const Duration(milliseconds: 260);
  @override
  Duration get reverseTransitionDuration => const Duration(milliseconds: 180);

  @override
  AnimationController createAnimationController() {
    final c = super.createAnimationController();
    return c..addListener(() => _veil.value = Curves.easeOut.transform(c.value));
  }

  @override
  void install() {
    _RecedeState.freeze();
    super.install();
  }

  @override
  void dispose() {
    _veil.value = 0;
    super.dispose();
  }

  @override
  Widget buildPage(BuildContext context, Animation<double> animation, Animation<double> secondaryAnimation) => const SizedBox.shrink();

  @override
  Widget buildTransitions(BuildContext context, Animation<double> animation, Animation<double> secondaryAnimation, Widget child) {
    final size = MediaQuery.sizeOf(context), pad = MediaQuery.paddingOf(context);
    final row = math.max(50.0, MediaQuery.textScalerOf(context).scale(15) * 1.4 + 24);
    final menuH = row * actions.length;
    final posterH = (size.height - pad.vertical - menuH - 64).clamp(90.0, 270.0), posterW = posterH / 1.5;
    final top = pad.top + math.max(16, (size.height - pad.vertical - posterH - menuH - 16) / 2);
    final to = Rect.fromLTWH((size.width - posterW) / 2, top, posterW, posterH);
    final menuW = math.min(size.width - 48, 290.0);
    final t = CurvedAnimation(parent: animation, curve: Curves.easeOutBack, reverseCurve: Curves.easeInCubic);
    final f = CurvedAnimation(parent: animation, curve: Curves.easeOut);
    return AnimatedBuilder(
      animation: animation,
      builder: (context, _) => Stack(children: [
        Positioned.fill(
          child: IgnorePointer(
            child: ColoredBox(color: Colors.black.withValues(alpha: 0.42 * f.value)),
          ),
        ),
        Positioned.fromRect(
          rect: Rect.lerp(from, to, t.value)!,
          child: DecoratedBox(
            decoration: BoxDecoration(borderRadius: BorderRadius.circular(16), boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.5 * f.value), blurRadius: 40, offset: const Offset(0, 18))]),
            child: Cover(poster, radius: 16),
          ),
        ),
        Positioned(
          left: (size.width - menuW) / 2,
          top: to.bottom + 16,
          width: menuW,
          child: Opacity(
            opacity: f.value,
            child: Transform.scale(
              scale: 0.85 + 0.15 * t.value,
              alignment: Alignment.topCenter,
              child: Material(
                color: C.sheet,
                borderRadius: BorderRadius.circular(20),
                clipBehavior: Clip.antiAlias,
                child: Semantics(
                  label: 'Menu for $title',
                  container: true,
                  explicitChildNodes: true,
                  child: Column(children: [
                    for (final (i, m) in actions.indexed)
                      InkWell(
                        highlightColor: Colors.white10,
                        onTap: () {
                          Navigator.of(context).pop();
                          m.run();
                        },
                        child: Container(
                          height: row,
                          padding: const EdgeInsets.symmetric(horizontal: 18),
                          decoration: BoxDecoration(border: i == 0 ? null : const Border(top: BorderSide(color: Color(0x14FFFFFF)))),
                          child: Row(children: [
                            Expanded(child: Text(m.label, maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(15, w: FontWeight.w500, color: m.danger ? C.danger : (m.on ? C.gold : C.ink)))),
                            Icon(m.icon, size: 21, color: m.danger ? C.danger : (m.on ? C.gold : C.ink2)),
                          ]),
                        ),
                      ),
                  ]),
                ),
              ),
            ),
          ),
        ),
      ]),
    );
  }
}

/// A tick that draws itself in the middle of the screen, with a small buzz.
void celebrate(BuildContext context) {
  HapticFeedback.mediumImpact();
  final overlay = Navigator.of(context, rootNavigator: true).overlay!;
  late final OverlayEntry e;
  e = OverlayEntry(builder: (_) => _Tick(() => e.remove()));
  overlay.insert(e);
}

class _Tick extends StatefulWidget {
  final VoidCallback done;
  const _Tick(this.done);
  @override
  State<_Tick> createState() => _TickState();
}

class _TickState extends State<_Tick> with SingleTickerProviderStateMixin {
  late final c = AnimationController(vsync: this, duration: const Duration(milliseconds: 800));
  @override
  void initState() {
    super.initState();
    c.forward().whenComplete(widget.done);
  }

  @override
  void dispose() {
    c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => IgnorePointer(
        child: Center(
          child: AnimatedBuilder(
            animation: c,
            builder: (_, __) {
              final pop = const Interval(0, 0.35, curve: Curves.easeOutBack).transform(c.value);
              final draw = const Interval(0.18, 0.5, curve: Curves.easeOutCubic).transform(c.value);
              final ring = const Interval(0.2, 0.75, curve: Curves.easeOutCubic).transform(c.value);
              final out = const Interval(0.78, 1, curve: Curves.easeIn).transform(c.value);
              return Opacity(
                opacity: 1 - out,
                child: Transform.scale(scale: 0.5 + 0.5 * pop, child: CustomPaint(size: const Size.square(120), painter: _TickPainter(draw, ring))),
              );
            },
          ),
        ),
      );
}

class _TickPainter extends CustomPainter {
  final double draw, ring;
  _TickPainter(this.draw, this.ring);
  @override
  void paint(Canvas canvas, Size s) {
    final c = s.center(Offset.zero), r = s.width / 2;
    if (ring > 0 && ring < 1) {
      canvas.drawCircle(
          c,
          r * (0.9 + 0.7 * ring),
          Paint()
            ..color = C.gold.withValues(alpha: 0.5 * (1 - ring))
            ..style = PaintingStyle.stroke
            ..strokeWidth = 6 * (1 - ring) + 1);
    }
    canvas.drawCircle(c, r * 0.9, Paint()..color = C.gold);
    final path = Path()
      ..moveTo(s.width * 0.31, s.height * 0.52)
      ..lineTo(s.width * 0.45, s.height * 0.65)
      ..lineTo(s.width * 0.70, s.height * 0.37);
    final m = path.computeMetrics().first;
    canvas.drawPath(
        m.extractPath(0, m.length * draw),
        Paint()
          ..color = C.onGold
          ..style = PaintingStyle.stroke
          ..strokeWidth = 9
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round);
  }

  @override
  bool shouldRepaint(_TickPainter o) => o.draw != draw || o.ring != ring;
}

/// The poster keeps its place while it grows into the title page and shrinks back.
Widget posterFlight(BuildContext _, Animation<double> a, HeroFlightDirection d, BuildContext from, BuildContext to, String? url, [int px = 342]) => AnimatedBuilder(
      animation: a,
      builder: (_, __) => ClipRRect(borderRadius: BorderRadius.circular(ui.lerpDouble(14, 0, Curves.easeOut.transform(a.value))!), child: Cover(url, radius: 0, px: px)),
    );

/// The page fades in around the travelling poster.
Route<T> titleRoute<T>(Widget page) => PageRouteBuilder<T>(
      pageBuilder: (_, __, ___) => page,
      transitionDuration: const Duration(milliseconds: 320),
      reverseTransitionDuration: const Duration(milliseconds: 260),
      transitionsBuilder: (_, a, __, child) => FadeTransition(opacity: CurvedAnimation(parent: a, curve: const Interval(0, 0.7, curve: Curves.easeOut)), child: child),
    );

String meta(Media m) => [if (m.year != '—') m.year, if (m.length.isNotEmpty) m.length, if (m.genres.isNotEmpty) m.genres.first].join('   ');
