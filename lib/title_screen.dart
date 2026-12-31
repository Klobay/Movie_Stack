import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import 'models.dart';
import 'motion.dart';
import 'services.dart';
import 'store.dart';
import 'theme.dart';
import 'widgets.dart';

/// [scope] keeps the travelling poster unique when a title is on screen more than once.
Future<void> openTitle(BuildContext c, Media m, String scope) => Navigator.of(c).push(titleRoute(TitleScreen(m, heroTag: '$scope/${m.key}')));

void markWatched(BuildContext c, Media m, {DateTime? on, double? rating}) {
  final undo = store.markWatched(m, on: on, rating: rating);
  celebrate(c);
  toast(c, rating == null ? 'Marked as watched' : 'Rated ${rating.toStringAsFixed(1)}', undo: undo);
}

void moveTo(BuildContext c, Media m, WatchStatus s) {
  HapticFeedback.selectionClick();
  toast(c, 'Moved to ${s.label}', undo: store.setStatus(m, s));
}

void addToWishlist(BuildContext c, Media m) {
  HapticFeedback.selectionClick();
  store.add(m);
  toast(c, 'Added to your wishlist', undo: () => store.remove(m));
  // Running time, seasons and horror tags are not in search results.
  unawaited(Tmdb.detail(m.type, m.tmdbId).then((d) => store.learn(d.media)).catchError((Object _) {}));
}

void seenNext(BuildContext c, Media m, Episode e) {
  if (store.setEpisodes(m, [e], true)) {
    celebrate(c);
    toast(c, 'You’re caught up on ${m.title}');
  } else {
    HapticFeedback.lightImpact();
  }
}

String episodeName(Episode e) => 'S${e.$1} E${e.$2}';

Future<void> removeTitle(BuildContext c, Media m, {VoidCallback? then}) async {
  if (!await confirm(c, 'Remove title?', '“${m.title}” leaves your library, with its rating, note, episodes and watch dates.', 'Remove', danger: true)) return;
  store.remove(m);
  if (c.mounted) toast(c, 'Removed from your library');
  then?.call();
}

/// A poster that opens its title, and lifts into a menu when held.
class PosterCard extends StatelessWidget {
  final Media media;
  final String scope;
  final double? width;
  const PosterCard(this.media, this.scope, {super.key, this.width});

  void _menu(BuildContext c) {
    HapticFeedback.mediumImpact();
    final box = c.findRenderObject()! as RenderBox;
    final m = store.find(media) ?? media, next = store.next(m);
    final page = Navigator.of(c).context;
    Navigator.of(c).push(LiftMenu(box.localToGlobal(Offset.zero) & box.size, m.posterUrl, m.title, [
      if (next != null && m.status == WatchStatus.watching) MenuAction(Icons.playlist_add_check_rounded, 'Seen ${episodeName(next)}', () => seenNext(c, m, next)),
      if (m.status != WatchStatus.watched) MenuAction(Icons.check_rounded, 'Mark as watched', () => markWatched(c, m)),
      MenuAction(Icons.star_outline_rounded, m.rating == null ? 'Rate' : 'Change rating', () => showSheet<void>(page, (_) => RateSheet(m))),
      if (m.status != WatchStatus.watching) MenuAction(Icons.play_arrow_rounded, 'Watching now', () => moveTo(c, m, WatchStatus.watching)),
      if (m.status != WatchStatus.wishlist) MenuAction(Icons.bookmark_outline_rounded, m.saved ? 'Move to wishlist' : 'Add to wishlist', () => m.saved ? moveTo(c, m, WatchStatus.wishlist) : addToWishlist(c, m)),
      if (m.saved) MenuAction(Icons.delete_outline_rounded, 'Remove', () => removeTitle(page, m), danger: true),
    ]));
  }

  @override
  Widget build(BuildContext context) {
    final m = store.find(media) ?? media, next = store.next(m);
    final (icon, text) = switch (m.status) {
      WatchStatus.watching when next != null => (Icons.play_arrow_rounded, episodeName(next)),
      WatchStatus.watching => (Icons.play_arrow_rounded, ''),
      WatchStatus.watched when m.rating != null => (Icons.star_rounded, m.rating!.toStringAsFixed(1)),
      WatchStatus.watched => (Icons.check_rounded, ''),
      WatchStatus.wishlist => (Icons.bookmark_rounded, ''),
      null => (null, ''),
    };
    final said = [m.title, if (m.status != null) m.status!.label, if (m.rating != null) 'rated ${m.rating}'].join(', ');
    return Bounce(
      label: said,
      onTap: () => openTitle(context, m, scope),
      onLongPress: () => _menu(context),
      child: SizedBox(
        width: width,
        child: AspectRatio(
          aspectRatio: 2 / 3,
          child: Stack(fit: StackFit.expand, children: [
            Hero(tag: '$scope/${m.key}', flightShuttleBuilder: (a, b, d, e, f) => posterFlight(a, b, d, e, f, m.posterUrl), child: Cover(m.posterUrl)),
            if (icon != null)
              Positioned(
                left: 6,
                bottom: 6,
                child: Container(
                  constraints: const BoxConstraints(minHeight: 24, minWidth: 24),
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(color: const Color(0xCC0C0A0B), borderRadius: BorderRadius.circular(12)),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Icon(icon, size: 14, color: C.gold),
                    if (text.isNotEmpty) ...[
                      const SizedBox(width: 3),
                      Text(text, textScaler: MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.4), style: ts(12, w: FontWeight.w600)),
                    ],
                  ]),
                ),
              ),
          ]),
        ),
      ),
    );
  }
}

class TitleScreen extends StatefulWidget {
  final Media media;
  final String heroTag;
  const TitleScreen(this.media, {super.key, required this.heroTag});
  @override
  State<TitleScreen> createState() => _TitleState();
}

class _TitleState extends State<TitleScreen> {
  late Media known = widget.media;
  Map<String, List<WatchOption>>? watch;
  bool failed = false, story = false;
  final offset = ValueNotifier<double>(0);
  int? season;
  static String? region;

  @override
  void initState() {
    super.initState();
    _load();
    if (region == null) _region();
  }

  @override
  void dispose() {
    offset.dispose();
    super.dispose();
  }

  Future<void> _region() async {
    final saved = (await SharedPreferences.getInstance()).getString('region');
    if (mounted) setState(() => region = saved ?? WidgetsBinding.instance.platformDispatcher.locale.countryCode ?? 'US');
  }

  Future<void> _load() async {
    setState(() => failed = false);
    try {
      final d = await Tmdb.detail(known.type, known.tmdbId);
      store.learn(d.media);
      if (mounted) setState(() { known = known.withFacts(d.media); watch = d.watch; });
    } catch (_) {
      if (mounted) setState(() => failed = true);
    }
  }

  void _more(Media m) => showSheet<void>(
        context,
        (c) => Column(children: [
          InfoRow('Open on TMDB', '', () {
            Navigator.pop(c);
            _open('https://www.themoviedb.org/${m.type.key}/${m.tmdbId}');
          }),
          if (m.saved)
            InfoRow('Remove from library', '', () {
              Navigator.pop(c);
              removeTitle(context, m, then: () {
                if (mounted) Navigator.pop(context);
              });
            }, color: C.danger),
        ]),
      );

  Future<void> _open(String url) async {
    final ok = await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication).catchError((Object _) => false);
    if (!ok && mounted) toast(context, 'Couldn’t open the link', error: true);
  }

  Widget _action(IconData icon, String label, bool on, VoidCallback tap) => Expanded(
        child: Bounce(
          onTap: tap,
          selected: on,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 220),
            constraints: const BoxConstraints(minHeight: 64),
            padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
            decoration: BoxDecoration(color: on ? const Color(0x29F4B942) : const Color(0x17FFFFFF), borderRadius: BorderRadius.circular(18)),
            child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
              AnimatedSwitcher(
                  duration: const Duration(milliseconds: 260),
                  transitionBuilder: (w, a) => ScaleTransition(scale: CurvedAnimation(parent: a, curve: Curves.easeOutBack), child: w),
                  child: Icon(icon, key: ValueKey(icon), size: 23, color: on ? C.gold : C.ink)),
              const SizedBox(height: 4),
              Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(12.5, w: FontWeight.w500, color: on ? C.gold : C.ink)),
            ]),
          ),
        ),
      );

  Widget _episodes(Media m) {
    final seasons = (m.seasons ?? const <int, int>{}).keys.toList()..sort();
    if (seasons.isEmpty) return const SizedBox.shrink();
    final seen = store.seen(m), next = store.next(m);
    final s = season ?? next?.$1 ?? seasons.last, n = m.seasons![s] ?? 0;
    final left = [for (var e = 1; e <= n; e++) if (!seen.contains((s, e))) e].length;
    return _Section(
      seasons.length == 1 ? 'Episodes' : 'Season $s',
      trailing: Text(left == 0 ? 'All seen' : '$left left', style: ts(14, color: C.ink2)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (seasons.length > 1) ...[
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            clipBehavior: Clip.none,
            child: Row(children: [for (final x in seasons) Padding(padding: const EdgeInsets.only(right: 8), child: ChipPill('$x', x == s, () => setState(() => season = x)))]),
          ),
          const SizedBox(height: 12),
        ],
        LayoutBuilder(builder: (_, box) {
          final cols = math.max(4, ((box.maxWidth + 6) / 54).floor()), w = (box.maxWidth - 6 * (cols - 1)) / cols;
          return Wrap(spacing: 6, runSpacing: 6, children: [
            for (var e = 1; e <= n; e++)
              Bounce(
                label: 'Episode $e, ${seen.contains((s, e)) ? 'seen' : 'not seen'}',
                selected: seen.contains((s, e)),
                onTap: () {
                  if (seen.contains((s, e))) {
                    HapticFeedback.selectionClick();
                    store.setEpisodes(m, [(s, e)], false);
                  } else {
                    seenNext(context, m, (s, e));
                  }
                },
                onLongPress: () {
                  HapticFeedback.mediumImpact();
                  final upTo = airedEpisodes(m).where((x) => x.$1 < s || (x.$1 == s && x.$2 <= e)).where((x) => !seen.contains(x)).toList();
                  if (upTo.isEmpty) return;
                  if (store.setEpisodes(m, upTo, true)) celebrate(context);
                },
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 240),
                  curve: Curves.easeOut,
                  width: w,
                  constraints: const BoxConstraints(minHeight: 48),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: seen.contains((s, e)) ? C.gold : const Color(0x1AFFFFFF),
                    borderRadius: BorderRadius.circular(12),
                    border: next == (s, e) ? Border.all(color: C.gold, width: 1.5) : null,
                  ),
                  child: Text('$e', textScaler: MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.5), style: ts(16, w: FontWeight.w600, color: seen.contains((s, e)) ? C.onGold : C.ink)),
                ),
              ),
          ]);
        }),
        const SizedBox(height: 10),
        Text('Hold an episode to mark everything before it too.', style: ts(13, color: C.muted)),
      ]),
    );
  }

  Widget _where(Media m) {
    final here = watch?[region] ?? const <WatchOption>[];
    return _Section(
      'Where to watch',
      trailing: (watch ?? const {}).isEmpty
          ? null
          : Bounce(
              onTap: () => showSheet<void>(context, (c) {
                final codes = {...watch!.keys, region!}.toList()..sort((a, b) => countryName(a).compareTo(countryName(b)));
                return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Your country', style: ts(20, w: FontWeight.w600, ls: -0.4)),
                  const SizedBox(height: 10),
                  for (final x in codes)
                    InfoRow(countryName(x), x == region ? 'Selected' : '', () async {
                      setState(() => region = x);
                      Navigator.pop(c);
                      await (await SharedPreferences.getInstance()).setString('region', x);
                    }),
                ]);
              }),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Text(countryName(region ?? ''), style: ts(14, color: C.gold, w: FontWeight.w600)),
                  const Icon(Icons.expand_more_rounded, size: 19, color: C.gold),
                ]),
              ),
            ),
      child: watch == null
          ? (failed ? OutlineBtn('Couldn’t load. Try again', onTap: _load) : const Shimmer(height: 64, radius: 18))
          : here.isEmpty
              ? Text(watch!.isEmpty ? 'No streaming service lists this title yet.' : 'Not on any service in ${countryName(region ?? '')} right now. Another country may have it.', style: ts(15, color: C.ink2, h: 1.45))
              : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Panel([
                    for (final o in here)
                      InfoRow(o.name, o.kind, () => _open(o.url),
                          icon: Icons.north_east_rounded,
                          leading: SizedBox.square(dimension: 38, child: Cover(o.logoUrl, radius: 9, px: 92))),
                  ]),
                  const SizedBox(height: 8),
                  Text('Availability by JustWatch', style: ts(12.5, color: C.muted)),
                ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final w = MediaQuery.sizeOf(context).width, h = MediaQuery.sizeOf(context).height, posterH = math.min(w * 1.5, h * 0.72);
    return Recede(
      child: Scaffold(
        backgroundColor: C.bg,
        body: ListenableBuilder(
          listenable: store,
          builder: (context, _) {
            final m = store.find(known) ?? known, st = store.find(known)?.status;
            final watches = store.watches(m), done = st == WatchStatus.watched, next = store.next(m);
            final poster = SizedBox(
              height: posterH,
              width: w,
              child: Stack(fit: StackFit.expand, children: [
                Hero(
                  tag: widget.heroTag,
                  flightShuttleBuilder: (a, b, d, e, f) => posterFlight(a, b, d, e, f, m.posterUrl),
                  child: Cover(m.posterUrl, radius: 0),
                ),
                // The sharp version fades in over the small one that travelled.
                Cover(m.posterUrl, radius: 0, px: 780),
              ]),
            );
            return Stack(children: [
              Positioned.fill(child: PosterGlow(m.posterUrl, strength: 0.5)),
              Positioned.fill(
                child: NotificationListener<ScrollUpdateNotification>(
                  onNotification: (n) {
                    if (n.metrics.axis == Axis.vertical) offset.value = n.metrics.pixels;
                    return false;
                  },
                  child: SingleChildScrollView(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    Stack(children: [
                      ShaderMask(
                        blendMode: BlendMode.dstIn,
                        shaderCallback: (r) => const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Colors.white, Colors.white, Color(0x40FFFFFF), Colors.transparent], stops: [0, 0.5, 0.75, 0.86]).createShader(r),
                        child: poster,
                      ),
                      Padding(
                        padding: EdgeInsets.fromLTRB(20, posterH * 0.80, 20, 0),
                        child: Entrance(
                          child: SizedBox(
                            width: double.infinity,
                            child: Column(children: [
                              Semantics(header: true, child: Text(m.title, textAlign: TextAlign.center, maxLines: 4, overflow: TextOverflow.ellipsis, style: ts(m.title.length > 26 ? 27 : 34, w: FontWeight.w700, ls: -1, h: 1.14))),
                              const SizedBox(height: 6),
                              Text(meta(m), textAlign: TextAlign.center, style: ts(14, color: C.ink2)),
                              const SizedBox(height: 18),
                              _MainButton(
                                done: done,
                                label: done ? 'Watched' : (next != null && st == WatchStatus.watching ? 'Seen ${episodeName(next)}' : 'Mark as watched'),
                                onTap: () => done
                                    ? showSheet<void>(context, (_) => HistorySheet(m))
                                    : (next != null && st == WatchStatus.watching ? seenNext(context, m, next) : markWatched(context, m)),
                              ),
                              const SizedBox(height: 8),
                              Row(children: [
                                _action(st == WatchStatus.wishlist ? Icons.bookmark_rounded : Icons.bookmark_outline_rounded, 'Wishlist', st == WatchStatus.wishlist, () {
                                  if (st == null) {
                                    addToWishlist(context, m);
                                  } else if (st != WatchStatus.wishlist) {
                                    moveTo(context, m, WatchStatus.wishlist);
                                  }
                                }),
                                const SizedBox(width: 8),
                                _action(m.rating == null ? Icons.star_outline_rounded : Icons.star_rounded, m.rating?.toStringAsFixed(1) ?? 'Rate', m.rating != null, () => showSheet<void>(context, (_) => RateSheet(m))),
                                const SizedBox(width: 8),
                                _action(Icons.play_arrow_rounded, 'Watching', st == WatchStatus.watching, () {
                                  if (st != WatchStatus.watching) moveTo(context, m, WatchStatus.watching);
                                }),
                              ]),
                            ]),
                          ),
                        ),
                      ),
                    ]),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                        if ((m.overview ?? '').isNotEmpty)
                          Bounce(
                            onTap: () => setState(() => story = !story),
                            child: Padding(
                              padding: const EdgeInsets.only(top: 20),
                              child: AnimatedSize(
                                duration: const Duration(milliseconds: 260),
                                curve: Curves.easeOutCubic,
                                alignment: Alignment.topCenter,
                                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                  Text(m.overview!, maxLines: story ? null : 3, overflow: story ? null : TextOverflow.ellipsis, style: ts(15, color: C.ink2, h: 1.5)),
                                  if (m.overview!.length > 120) Padding(padding: const EdgeInsets.only(top: 6), child: Text(story ? 'Less' : 'More', style: ts(14, w: FontWeight.w600))),
                                ]),
                              ),
                            ),
                          ),
                        if (m.isTv) _episodes(m),
                        _where(m),
                        if (m.saved)
                          _Section(
                            'Your notes',
                            child: Panel([
                              InfoRow(
                                  'Watched',
                                  watches.isEmpty ? (done ? 'Add a date' : 'Not yet') : (watches.length == 1 ? niceDay(watches.first.day) : '${watches.length} times, last ${niceDay(watches.first.day).toLowerCase()}'),
                                  () => showSheet<void>(context, (_) => HistorySheet(m))),
                              InfoRow((m.note ?? '').isEmpty ? 'Add a note' : m.note!, '', () => showSheet<void>(context, (_) => NoteSheet(m))),
                            ]),
                          ),
                        const SizedBox(height: 28),
                        Text('This product uses the TMDB API but is not endorsed or certified by TMDB.', textAlign: TextAlign.center, style: ts(12, color: C.muted, h: 1.4)),
                        SizedBox(height: MediaQuery.paddingOf(context).bottom + 28),
                      ]),
                    ),
                  ]),
                  ),
                ),
              ),
              Positioned(left: 0, right: 0, top: 0, child: BlurBar(m.title, offset, from: posterH * 0.80 - 70, side: 74)),
              Positioned(left: 16, top: MediaQuery.paddingOf(context).top + 8, child: GlassButton(Icons.arrow_back_rounded, 'Back', () => Navigator.pop(context))),
              Positioned(right: 16, top: MediaQuery.paddingOf(context).top + 8, child: GlassButton(Icons.more_horiz_rounded, 'More', () => _more(m))),
            ]);
          },
        ),
      ),
    );
  }
}

class _MainButton extends StatelessWidget {
  final bool done;
  final String label;
  final VoidCallback onTap;
  const _MainButton({required this.done, required this.label, required this.onTap});
  @override
  Widget build(BuildContext context) => Bounce(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 280),
          curve: Curves.easeOut,
          constraints: const BoxConstraints(minHeight: 56),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          decoration: BoxDecoration(color: done ? const Color(0x2EF4B942) : C.gold, borderRadius: BorderRadius.circular(18)),
          child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            Icon(Icons.check_rounded, size: 22, color: done ? C.gold : C.onGold),
            const SizedBox(width: 8),
            Flexible(child: Text(label, style: ts(16, w: FontWeight.w600, color: done ? C.gold : C.onGold))),
          ]),
        ),
      );
}

class _Section extends StatelessWidget {
  final String title;
  final Widget? trailing;
  final Widget child;
  const _Section(this.title, {this.trailing, required this.child});
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 30),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Wrap(alignment: WrapAlignment.spaceBetween, crossAxisAlignment: WrapCrossAlignment.center, spacing: 12, children: [
            Semantics(header: true, child: Text(title, style: ts(20, w: FontWeight.w600, ls: -0.4))),
            if (trailing != null) trailing!,
          ]),
          const SizedBox(height: 12),
          child,
        ]),
      );
}

/// Rows on one rounded surface.
class Panel extends StatelessWidget {
  final List<Widget> rows;
  const Panel(this.rows, {super.key});
  @override
  Widget build(BuildContext context) => DecoratedBox(
        decoration: BoxDecoration(color: const Color(0x14FFFFFF), borderRadius: BorderRadius.circular(18)),
        child: Column(children: [
          for (final (i, r) in rows.indexed) ...[if (i > 0) const Divider(height: 0.6, thickness: 0.6, indent: 16, color: Color(0x1FFFFFFF)), Padding(padding: const EdgeInsets.symmetric(horizontal: 16), child: r)],
        ]),
      );
}

class InfoRow extends StatelessWidget {
  final String label, value;
  final VoidCallback? onTap;
  final Widget? leading;
  final IconData? icon;
  final Color color;
  const InfoRow(this.label, this.value, this.onTap, {super.key, this.leading, this.icon, this.color = C.ink});
  @override
  Widget build(BuildContext context) => Bounce(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 54),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Row(children: [
              if (leading != null) ...[leading!, const SizedBox(width: 12)],
              Expanded(child: Text(label, maxLines: 4, overflow: TextOverflow.ellipsis, style: ts(15, w: FontWeight.w500, color: color, h: 1.35))),
              if (value.isNotEmpty) ...[const SizedBox(width: 12), ConstrainedBox(constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * 0.42), child: Text(value, textAlign: TextAlign.right, style: ts(14, color: C.muted)))],
              if (onTap != null) ...[const SizedBox(width: 6), Icon(icon ?? Icons.chevron_right_rounded, size: icon == null ? 21 : 17, color: C.muted)],
            ]),
          ),
        ),
      );
}

Future<DateTime?> pickDay(BuildContext c, [DateTime? from]) =>
    showDatePicker(context: c, initialDate: from ?? DateTime.now(), firstDate: DateTime(1920), lastDate: DateTime.now());

class RateSheet extends StatefulWidget {
  final Media media;
  const RateSheet(this.media, {super.key});
  @override
  State<RateSheet> createState() => _RateState();
}

class _RateState extends State<RateSheet> {
  late final now = store.find(widget.media);
  late double v = now?.rating ?? 7;
  DateTime day = DateTime.now();

  /// Rating something you haven't marked yet marks it watched. A show you're partway through stays Watching.
  late final finishes = now?.status != WatchStatus.watched && now?.status != WatchStatus.watching;

  void _save() {
    final page = Navigator.of(context).context;
    Navigator.pop(context);
    if (finishes) {
      markWatched(page, widget.media, on: day, rating: v);
    } else {
      final before = now?.rating;
      store.rate(widget.media, v);
      HapticFeedback.mediumImpact();
      toast(page, 'Rated ${v.toStringAsFixed(1)}', undo: () => store.rate(widget.media, before));
    }
  }

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          SizedBox(width: 48, height: 72, child: Cover(widget.media.posterUrl, radius: 9, px: 185)),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(widget.media.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: ts(19, w: FontWeight.w600, ls: -0.4, h: 1.2)),
              const SizedBox(height: 2),
              Text('How was it?', style: ts(14, color: C.muted)),
            ]),
          ),
          const SizedBox(width: 8),
          ExcludeSemantics(child: Text(v.toStringAsFixed(1), textScaler: MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.2), style: ts(50, color: C.gold, w: FontWeight.w700, ls: -2.4, h: 1).copyWith(fontFeatures: const [FontFeature.tabularFigures()]))),
        ]),
        const SizedBox(height: 18),
        SliderTheme(
          data: const SliderThemeData(
            trackHeight: 10,
            activeTrackColor: C.gold,
            inactiveTrackColor: Color(0xFF3B3536),
            activeTickMarkColor: Colors.transparent,
            inactiveTickMarkColor: Colors.transparent,
            thumbColor: Colors.white,
            overlayColor: Color(0x22F4B942),
            thumbShape: RoundSliderThumbShape(enabledThumbRadius: 15, elevation: 4),
            trackShape: RoundedRectSliderTrackShape(),
            showValueIndicator: ShowValueIndicator.never,
            padding: EdgeInsets.symmetric(horizontal: 4, vertical: 8),
          ),
          child: Slider(
            value: v,
            max: 10,
            divisions: 20,
            label: 'Rating',
            semanticFormatterCallback: (x) => '${x.toStringAsFixed(1)} out of 10',
            onChanged: (x) {
              if (x != v) HapticFeedback.selectionClick();
              setState(() => v = x);
            },
          ),
        ),
        Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [Text('Awful', style: ts(13, color: C.muted)), Text('Masterpiece', style: ts(13, color: C.muted))]),
        const SizedBox(height: 16),
        if (finishes)
          Panel([
            InfoRow('Watched on', niceDay(dayKey(day)), () async {
              final d = await pickDay(context, day);
              if (d != null && mounted) setState(() => day = d);
            })
          ])
        else if (now?.rating != null)
          Panel([
            InfoRow('Remove rating', '', () {
              Navigator.pop(context);
              store.rate(widget.media, null);
            }, color: C.danger)
          ]),
        const SizedBox(height: 16),
        PrimaryButton('Save rating', weight: FontWeight.w600, onTap: _save),
      ]);
}

class HistorySheet extends StatelessWidget {
  final Media media;
  const HistorySheet(this.media, {super.key});
  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: store,
        builder: (context, _) {
          final list = store.watches(media), watched = store.find(media)?.status == WatchStatus.watched;
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('When you watched it', style: ts(20, w: FontWeight.w600, ls: -0.4)),
            const SizedBox(height: 12),
            if (list.isEmpty)
              Text('No dates yet. Add one if you remember it.', style: ts(15, color: C.ink2, h: 1.45))
            else
              Panel([
                for (final w in list)
                  Row(children: [
                    Expanded(child: InfoRow(niceDay(w.day), '', null)),
                    IconButton(tooltip: 'Delete ${niceDay(w.day)}', icon: const Icon(Icons.close_rounded, size: 20, color: C.muted), onPressed: () => store.removeWatch(media, w)),
                  ]),
              ]),
            const SizedBox(height: 16),
            PrimaryButton(list.isEmpty ? 'Add a date' : 'I watched it again', weight: FontWeight.w600, onTap: () async {
              final d = await pickDay(context);
              if (d == null) return;
              watched ? store.addWatch(media, d) : store.markWatched(media, on: d);
              unawaited(HapticFeedback.mediumImpact());
            }),
          ]);
        },
      );
}

class NoteSheet extends StatefulWidget {
  final Media media;
  const NoteSheet(this.media, {super.key});
  @override
  State<NoteSheet> createState() => _NoteState();
}

class _NoteState extends State<NoteSheet> {
  late final c = TextEditingController(text: store.find(widget.media)?.note);
  @override
  void dispose() {
    c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('Your note', style: ts(20, w: FontWeight.w600, ls: -0.4)),
        const SizedBox(height: 12),
        TextField(
          controller: c,
          autofocus: true,
          minLines: 4,
          maxLines: 8,
          maxLength: 2000,
          textCapitalization: TextCapitalization.sentences,
          cursorColor: C.gold,
          style: ts(16, h: 1.45),
          decoration: InputDecoration(
            hintText: 'What stuck with you?',
            hintStyle: ts(16, color: C.muted),
            counterText: '',
            filled: true,
            fillColor: const Color(0x14FFFFFF),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(18), borderSide: BorderSide.none),
          ),
        ),
        const SizedBox(height: 16),
        PrimaryButton('Save note', weight: FontWeight.w600, onTap: () {
          store.setNote(widget.media, c.text);
          Navigator.pop(context);
        }),
      ]);
}

const _countries = {
  'AE': 'United Arab Emirates', 'AR': 'Argentina', 'AT': 'Austria', 'AU': 'Australia', 'BE': 'Belgium', 'BG': 'Bulgaria', 'BH': 'Bahrain', 'BR': 'Brazil',
  'CA': 'Canada', 'CH': 'Switzerland', 'CL': 'Chile', 'CO': 'Colombia', 'CZ': 'Czechia', 'DE': 'Germany', 'DK': 'Denmark', 'DZ': 'Algeria', 'EG': 'Egypt', 'ES': 'Spain',
  'FI': 'Finland', 'FR': 'France', 'GB': 'United Kingdom', 'GR': 'Greece', 'HK': 'Hong Kong', 'HU': 'Hungary', 'ID': 'Indonesia', 'IE': 'Ireland', 'IL': 'Israel',
  'IN': 'India', 'IQ': 'Iraq', 'IT': 'Italy', 'JO': 'Jordan', 'JP': 'Japan', 'KR': 'South Korea', 'KW': 'Kuwait', 'LB': 'Lebanon', 'LY': 'Libya', 'MA': 'Morocco', 'MX': 'Mexico',
  'MY': 'Malaysia', 'NG': 'Nigeria', 'NL': 'Netherlands', 'NO': 'Norway', 'NZ': 'New Zealand', 'OM': 'Oman', 'PE': 'Peru', 'PH': 'Philippines', 'PK': 'Pakistan', 'PL': 'Poland',
  'PS': 'Palestine', 'PT': 'Portugal', 'QA': 'Qatar', 'RO': 'Romania', 'RU': 'Russia', 'SA': 'Saudi Arabia', 'SE': 'Sweden', 'SG': 'Singapore', 'TH': 'Thailand', 'TN': 'Tunisia',
  'TR': 'Türkiye', 'TW': 'Taiwan', 'UA': 'Ukraine', 'US': 'United States', 'YE': 'Yemen', 'ZA': 'South Africa',
};
String countryName(String code) => _countries[code] ?? code;
