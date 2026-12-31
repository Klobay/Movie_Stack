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
/// [px] is the size the poster is already shown at, so it travels without loading again.
Future<void> openTitle(BuildContext c, Media m, String scope, {int px = 342}) => Navigator.of(c).push(titleRoute(TitleScreen(m, heroTag: '$scope/${m.key}', px: px)));

void markWatched(BuildContext c, Media m, {double? rating}) {
  final undo = store.markWatched(m, rating: rating);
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

/// Marks episodes seen or not, and always says so.
void markEpisodes(BuildContext c, Media m, List<Episode> list, bool on) {
  if (list.isEmpty) return;
  final (:done, :undo) = store.setEpisodes(m, list, on);
  final what = list.length == 1 ? episodeName(list.first) : '${list.length} episodes';
  if (done) {
    celebrate(c);
    toast(c, 'You finished ${m.title}', undo: undo);
  } else {
    HapticFeedback.lightImpact();
    toast(c, on ? '$what marked as seen' : '$what marked as not seen', undo: undo);
  }
}

String episodeName(Episode e) => 'S${e.$1} E${e.$2}';

Future<void> removeTitle(BuildContext c, Media m, {VoidCallback? then}) async {
  if (!await confirm(c, 'Remove title?', '“${m.title}” leaves your library, with its rating, note and episodes.', 'Remove', danger: true)) return;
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
      if (next != null && m.status == WatchStatus.watching) MenuAction(Icons.playlist_add_check_rounded, 'Mark ${episodeName(next)} as seen', () => markEpisodes(c, m, [next], true)),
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
  final int px;
  const TitleScreen(this.media, {super.key, required this.heroTag, this.px = 342});
  @override
  State<TitleScreen> createState() => _TitleState();
}

class _TitleState extends State<TitleScreen> {
  late Media known = widget.media;
  final watch = ValueNotifier<Map<String, List<WatchOption>>?>(null);
  final failed = ValueNotifier(false);
  final offset = ValueNotifier<double>(0);
  bool story = false;

  /// False while the page is still opening. Heavy parts wait for it, to keep the opening smooth.
  bool arrived = false;
  int? season;
  static String? region;
  Animation<double>? opening;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (opening != null || arrived) return;
    opening = ModalRoute.of(context)?.animation;
    if (opening == null || opening!.isCompleted) {
      _arrive();
    } else {
      opening!.addStatusListener(_opened);
    }
  }

  void _opened(AnimationStatus s) {
    if (s != AnimationStatus.completed) return;
    opening!.removeStatusListener(_opened);
    if (mounted) setState(_arrive);
  }

  void _arrive() {
    arrived = true;
    _load();
    if (region == null) _region();
  }

  @override
  void dispose() {
    opening?.removeStatusListener(_opened);
    offset.dispose();
    watch.dispose();
    failed.dispose();
    super.dispose();
  }

  Future<void> _region() async {
    final saved = (await SharedPreferences.getInstance()).getString('region');
    region = saved ?? WidgetsBinding.instance.platformDispatcher.locale.countryCode ?? 'US';
  }

  Future<void> _load() async {
    failed.value = false;
    try {
      final d = await Tmdb.detail(known.type, known.tmdbId);
      if (!mounted) return store.learn(d.media);
      setState(() => known = known.withFacts(d.media));
      watch.value = d.watch;
      store.learn(d.media);
    } catch (_) {
      if (mounted) failed.value = true;
    }
  }

  void _more(Media m) => showSheet<void>(
        context,
        (c) => Column(children: [
          if (m.status == WatchStatus.watched)
            InfoRow('I watched it again', store.watches(m).length > 1 ? 'Watched ${store.watches(m).length} times' : '', () {
              Navigator.pop(c);
              store.addWatch(m, DateTime.now());
              celebrate(context);
            }, icon: Icons.replay_rounded),
          if (m.saved)
            InfoRow((m.note ?? '').isEmpty ? 'Add a note' : 'Edit your note', '', () {
              Navigator.pop(c);
              showSheet<void>(context, (_) => NoteSheet(m));
            }, icon: Icons.edit_outlined),
          InfoRow('Open on TMDB', '', () {
            Navigator.pop(c);
            _open('https://www.themoviedb.org/${m.type.key}/${m.tmdbId}');
          }, icon: Icons.north_east_rounded),
          if (m.saved)
            InfoRow('Remove from library', '', () {
              Navigator.pop(c);
              removeTitle(context, m, then: () {
                if (mounted) Navigator.pop(context);
              });
            }, color: C.danger, icon: Icons.delete_outline_rounded),
        ]),
      );

  Future<void> _open(String url) async {
    final ok = await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication).catchError((Object _) => false);
    if (!ok && mounted) toast(context, 'Couldn’t open the link', error: true);
  }

  void _status(Media m, WatchStatus s) {
    if (store.find(m)?.status == s) return;
    if (s == WatchStatus.watched) {
      markWatched(context, m);
    } else if (s == WatchStatus.wishlist && !m.saved) {
      addToWishlist(context, m);
    } else {
      moveTo(context, m, s);
    }
  }

  Widget _action(IconData icon, String label, VoidCallback tap, {bool on = false}) => Expanded(
        child: Bounce(
          onTap: tap,
          child: Container(
            constraints: const BoxConstraints(minHeight: 54),
            padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 10),
            decoration: BoxDecoration(color: const Color(0x17FFFFFF), borderRadius: BorderRadius.circular(20)),
            child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              Icon(icon, size: 21, color: on ? C.gold : C.ink),
              const SizedBox(width: 8),
              Flexible(child: Text(label, textAlign: TextAlign.center, style: ts(14.5, w: FontWeight.w600, color: on ? C.gold : C.ink))),
            ]),
          ),
        ),
      );

  Widget _episodes(Media m) {
    final seasons = (m.seasons ?? const <int, int>{}).keys.toList()..sort();
    if (seasons.isEmpty) return const SizedBox.shrink();
    final seen = store.seen(m), all = airedEpisodes(m), next = store.next(m);
    final s = season ?? next?.$1 ?? seasons.last, n = m.seasons![s] ?? 0;
    final here = [for (var e = 1; e <= n; e++) (s, e)], unseen = here.where((e) => !seen.contains(e)).toList();
    final count = all.where(seen.contains).length;
    return _Section(
      'Episodes',
      trailing: Text(count == all.length ? 'All seen' : '$count of ${all.length} seen', style: ts(14, color: C.ink2)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(3),
          child: TweenAnimationBuilder<double>(
            tween: Tween(end: count / all.length),
            duration: const Duration(milliseconds: 300),
            curve: Curves.easeOutCubic,
            builder: (_, v, __) => LinearProgressIndicator(value: v, minHeight: 5, backgroundColor: const Color(0x1FFFFFFF)),
          ),
        ),
        const SizedBox(height: 16),
        if (seasons.length > 1) ...[
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            clipBehavior: Clip.none,
            child: Row(children: [for (final x in seasons) Padding(padding: const EdgeInsets.only(right: 8), child: ChipPill('Season $x', x == s, () => setState(() => season = x)))]),
          ),
          const SizedBox(height: 14),
        ],
        LayoutBuilder(builder: (_, box) {
          final cols = math.max(4, ((box.maxWidth + 8) / 66).floor()), w = (box.maxWidth - 8 * (cols - 1)) / cols;
          return Wrap(spacing: 8, runSpacing: 8, children: [
            for (final e in here)
              _EpisodeBox(
                e.$2,
                seen.contains(e),
                w,
                key: ValueKey(e),
                onTap: () => markEpisodes(context, m, [e], !seen.contains(e)),
                onHold: () => markEpisodes(context, m, all.where((x) => (x.$1 < s || (x.$1 == s && x.$2 <= e.$2)) && !seen.contains(x)).toList(), true),
              ),
          ]);
        }),
        const SizedBox(height: 14),
        OutlineBtn(
          unseen.isEmpty ? 'Mark season $s as not seen' : 'Mark all of season $s as seen',
          onTap: () => unseen.isEmpty ? markEpisodes(context, m, here, false) : markEpisodes(context, m, unseen, true),
        ),
        const SizedBox(height: 10),
        Text('Hold an episode to mark everything up to it.', style: ts(13, color: C.muted)),
      ]),
    );
  }

  Widget _where(Media m) => ListenableBuilder(
        listenable: Listenable.merge([watch, failed]),
        builder: (c, _) => StatefulBuilder(builder: (c, redraw) {
          final all = watch.value, here = all?[region] ?? const <WatchOption>[];
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Wrap(alignment: WrapAlignment.spaceBetween, crossAxisAlignment: WrapCrossAlignment.center, spacing: 12, children: [
              Text('Where to watch', style: ts(20, w: FontWeight.w600, ls: -0.4)),
              if (all != null && all.isNotEmpty)
                Bounce(
                  onTap: () => showSheet<void>(c, (d) {
                    final codes = {...all.keys, region!}.toList()..sort((a, b) => countryName(a).compareTo(countryName(b)));
                    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('Your country', style: ts(20, w: FontWeight.w600, ls: -0.4)),
                      const SizedBox(height: 10),
                      for (final x in codes)
                        InfoRow(countryName(x), '', () async {
                          redraw(() => region = x);
                          Navigator.pop(d);
                          await (await SharedPreferences.getInstance()).setString('region', x);
                        }, chosen: x == region),
                    ]);
                  }),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 44),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      Text(countryName(region ?? ''), style: ts(14, color: C.gold, w: FontWeight.w600)),
                      const Icon(Icons.expand_more_rounded, size: 19, color: C.gold),
                    ]),
                  ),
                ),
            ]),
            const SizedBox(height: 12),
            if (all == null && failed.value)
              OutlineBtn('Couldn’t load. Try again', onTap: _load)
            else if (all == null)
              const Shimmer(height: 162, radius: 18)
            else if (here.isEmpty)
              Text(all.isEmpty ? 'No streaming service lists this title yet.' : 'Not on any service in ${countryName(region ?? '')} right now. Another country may have it.', style: ts(15, color: C.ink2, h: 1.45))
            else ...[
              Panel([
                for (final o in here) InfoRow(o.name, o.kind, () => _open(o.url), icon: Icons.north_east_rounded, leading: SizedBox.square(dimension: 38, child: Cover(o.logoUrl, radius: 9, px: 92))),
              ]),
              const SizedBox(height: 10),
              Text('Availability by JustWatch', style: ts(12.5, color: C.muted)),
            ],
          ]);
        }),
      );

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context), pad = MediaQuery.paddingOf(context), posterH = math.min(size.width * 1.5, size.height * 0.62);
    return Recede(
      child: Scaffold(
        backgroundColor: C.bg,
        body: BackdropGroup(
          child: StoreBuilder((context) {
            final m = store.find(known) ?? known;
            return Stack(children: [
              Positioned.fill(
                child: NotificationListener<ScrollUpdateNotification>(
                  onNotification: (n) {
                    if (n.metrics.axis == Axis.vertical) offset.value = n.metrics.pixels;
                    return false;
                  },
                  child: SingleChildScrollView(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      Stack(children: [
                        RepaintBoundary(
                          child: SizedBox(
                            height: posterH,
                            child: Stack(fit: StackFit.expand, children: [
                              Hero(
                                tag: widget.heroTag,
                                createRectTween: (a, b) => RectTween(begin: a, end: b),
                                flightShuttleBuilder: (a, b, d, e, f) => posterFlight(a, b, d, e, f, m.posterUrl, widget.px),
                                child: Cover(m.posterUrl, radius: 0, px: widget.px),
                              ),
                              // The sharp version fades in over the small one that travelled.
                              if (arrived) Cover(m.posterUrl, radius: 0, px: 780, holdColor: Colors.transparent),
                              const DecoratedBox(
                                decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0x000E0C0D), Color(0xCC0E0C0D), C.bg, C.bg], stops: [0.45, 0.76, 0.88, 1])),
                              ),
                            ]),
                          ),
                        ),
                        Padding(
                          padding: EdgeInsets.fromLTRB(20, posterH * 0.78, 20, 0),
                          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                            Semantics(header: true, child: Text(m.title, textAlign: TextAlign.center, maxLines: 4, overflow: TextOverflow.ellipsis, style: ts(m.title.length > 26 ? 26 : 32, w: FontWeight.w700, ls: -1, h: 1.14))),
                            const SizedBox(height: 6),
                            Text(meta(m), textAlign: TextAlign.center, style: ts(14, color: C.ink2)),
                            const SizedBox(height: 20),
                            Segmented<WatchStatus>(
                              const [(WatchStatus.wishlist, 'Wishlist', Icons.bookmark_outline_rounded), (WatchStatus.watching, 'Watching', Icons.play_arrow_rounded), (WatchStatus.watched, 'Watched', Icons.check_rounded)],
                              m.status,
                              (s) => _status(m, s),
                            ),
                            const SizedBox(height: 10),
                            Row(children: [
                              _action(m.rating == null ? Icons.star_outline_rounded : Icons.star_rounded, m.rating == null ? 'Rate' : 'Rated ${m.rating!.toStringAsFixed(1)}', () => showSheet<void>(context, (_) => RateSheet(m)), on: m.rating != null),
                              const SizedBox(width: 10),
                              _action(Icons.live_tv_rounded, 'Where to watch', () => showSheet<void>(context, (_) => _where(m))),
                            ]),
                          ]),
                        ),
                      ]),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 20),
                        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                          if ((m.overview ?? '').isNotEmpty)
                            Bounce(
                              onTap: () => setState(() => story = !story),
                              child: Padding(
                                padding: const EdgeInsets.only(top: 22),
                                child: AnimatedSize(
                                  duration: const Duration(milliseconds: 220),
                                  curve: Curves.easeOutCubic,
                                  alignment: Alignment.topCenter,
                                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                    Text(m.overview!, maxLines: story ? null : 3, overflow: story ? null : TextOverflow.ellipsis, style: ts(15, color: C.ink2, h: 1.5)),
                                    if (m.overview!.length > 120) Padding(padding: const EdgeInsets.only(top: 6), child: Text(story ? 'Less' : 'More', style: ts(14, w: FontWeight.w600))),
                                  ]),
                                ),
                              ),
                            ),
                          if (arrived && m.isTv) _episodes(m),
                          if (arrived && (m.note ?? '').isNotEmpty) _Section('Your note', child: Panel([InfoRow(m.note!, '', () => showSheet<void>(context, (_) => NoteSheet(m)), icon: Icons.edit_outlined)])),
                          const SizedBox(height: 32),
                          Text('This product uses the TMDB API but is not endorsed or certified by TMDB.', textAlign: TextAlign.center, style: ts(12, color: C.muted, h: 1.4)),
                          SizedBox(height: pad.bottom + 28),
                        ]),
                      ),
                    ]),
                  ),
                ),
              ),
              Positioned(left: 0, right: 0, top: 0, child: BlurBar(m.title, offset, from: posterH * 0.78 - 60, side: 74)),
              Positioned(left: 16, top: pad.top + 8, child: GlassButton(Icons.arrow_back_rounded, 'Back', () => Navigator.pop(context))),
              Positioned(right: 16, top: pad.top + 8, child: GlassButton(Icons.more_horiz_rounded, 'More', () => _more(m))),
            ]);
          }),
        ),
      ),
    );
  }
}

/// An episode. Seen is gold with a tick, not seen is grey with only its number.
class _EpisodeBox extends StatelessWidget {
  final int number;
  final bool seen;
  final double width;
  final VoidCallback onTap, onHold;
  const _EpisodeBox(this.number, this.seen, this.width, {super.key, required this.onTap, required this.onHold});
  @override
  Widget build(BuildContext context) => Bounce(
        label: 'Episode $number, ${seen ? 'seen' : 'not seen'}',
        selected: seen,
        onTap: onTap,
        onLongPress: onHold,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOut,
          width: width,
          constraints: const BoxConstraints(minHeight: 54),
          alignment: Alignment.center,
          decoration: BoxDecoration(color: seen ? C.gold : const Color(0x17FFFFFF), borderRadius: BorderRadius.circular(14)),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              if (seen) const Padding(padding: EdgeInsets.only(right: 3), child: Icon(Icons.check_rounded, size: 17, color: C.onGold)),
              Text('$number', style: ts(16, w: FontWeight.w600, color: seen ? C.onGold : C.ink)),
            ]),
          ),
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

  /// Set when the row is one choice in a list: the chosen one gets a tick, the rest no arrow.
  final bool? chosen;
  const InfoRow(this.label, this.value, this.onTap, {super.key, this.leading, this.icon, this.color = C.ink, this.chosen});
  @override
  Widget build(BuildContext context) => Bounce(
        onTap: onTap,
        selected: chosen,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 54),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Row(children: [
              if (leading != null) ...[leading!, const SizedBox(width: 12)],
              Expanded(child: Text(label, maxLines: 4, overflow: TextOverflow.ellipsis, style: ts(15, w: FontWeight.w500, color: chosen == true ? C.gold : color, h: 1.35))),
              if (value.isNotEmpty) ...[const SizedBox(width: 12), ConstrainedBox(constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * 0.42), child: Text(value, textAlign: TextAlign.right, style: ts(14, color: C.muted)))],
              if (chosen == true) const Icon(Icons.check_rounded, size: 21, color: C.gold),
              if (onTap != null && chosen == null) ...[const SizedBox(width: 6), Icon(icon ?? Icons.chevron_right_rounded, size: icon == null ? 21 : 17, color: C.muted)],
            ]),
          ),
        ),
      );
}

class RateSheet extends StatefulWidget {
  final Media media;
  const RateSheet(this.media, {super.key});
  @override
  State<RateSheet> createState() => _RateState();
}

class _RateState extends State<RateSheet> {
  late final now = store.find(widget.media);
  late double v = now?.rating ?? 7;

  /// Rating something you haven't marked yet marks it watched. A show you're partway through stays Watching.
  late final finishes = now?.status != WatchStatus.watched && now?.status != WatchStatus.watching;

  void _save() {
    final page = Navigator.of(context).context;
    Navigator.pop(context);
    if (finishes) {
      markWatched(page, widget.media, rating: v);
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
          Text('Saving also marks it as watched.', textAlign: TextAlign.center, style: ts(14, color: C.ink2))
        else if (now?.rating != null)
          OutlineBtn('Remove rating', color: C.danger, onTap: () {
            Navigator.pop(context);
            store.rate(widget.media, null);
          }),
        const SizedBox(height: 16),
        PrimaryButton('Save rating', onTap: _save),
      ]);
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
        PrimaryButton('Save note', onTap: () {
          store.setNote(widget.media, c.text);
          Navigator.pop(context);
        }),
      ]);
}

const _countries = {
  'AE': 'United Arab Emirates',
  'AR': 'Argentina',
  'AT': 'Austria',
  'AU': 'Australia',
  'BE': 'Belgium',
  'BG': 'Bulgaria',
  'BH': 'Bahrain',
  'BR': 'Brazil',
  'CA': 'Canada',
  'CH': 'Switzerland',
  'CL': 'Chile',
  'CO': 'Colombia',
  'CZ': 'Czechia',
  'DE': 'Germany',
  'DK': 'Denmark',
  'DZ': 'Algeria',
  'EG': 'Egypt',
  'ES': 'Spain',
  'FI': 'Finland',
  'FR': 'France',
  'GB': 'United Kingdom',
  'GR': 'Greece',
  'HK': 'Hong Kong',
  'HU': 'Hungary',
  'ID': 'Indonesia',
  'IE': 'Ireland',
  'IL': 'Israel',
  'IN': 'India',
  'IQ': 'Iraq',
  'IT': 'Italy',
  'JO': 'Jordan',
  'JP': 'Japan',
  'KR': 'South Korea',
  'KW': 'Kuwait',
  'LB': 'Lebanon',
  'LY': 'Libya',
  'MA': 'Morocco',
  'MX': 'Mexico',
  'MY': 'Malaysia',
  'NG': 'Nigeria',
  'NL': 'Netherlands',
  'NO': 'Norway',
  'NZ': 'New Zealand',
  'OM': 'Oman',
  'PE': 'Peru',
  'PH': 'Philippines',
  'PK': 'Pakistan',
  'PL': 'Poland',
  'PS': 'Palestine',
  'PT': 'Portugal',
  'QA': 'Qatar',
  'RO': 'Romania',
  'RU': 'Russia',
  'SA': 'Saudi Arabia',
  'SE': 'Sweden',
  'SG': 'Singapore',
  'TH': 'Thailand',
  'TN': 'Tunisia',
  'TR': 'Türkiye',
  'TW': 'Taiwan',
  'UA': 'Ukraine',
  'US': 'United States',
  'YE': 'Yemen',
  'ZA': 'South Africa',
};
String countryName(String code) => _countries[code] ?? code;
