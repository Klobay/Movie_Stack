import 'dart:async';

import 'package:flutter/material.dart';
import 'library_screen.dart';
import 'models.dart';
import 'motion.dart';
import 'services.dart';
import 'store.dart';
import 'theme.dart';
import 'title_screen.dart';
import 'widgets.dart';

class DiscoverScreen extends StatefulWidget {
  const DiscoverScreen({super.key});
  @override
  State<DiscoverScreen> createState() => _DiscoverState();
}

class _DiscoverState extends State<DiscoverScreen> {
  static const _featured = 8;
  final _q = TextEditingController();
  final pages = PageController(viewportFraction: 0.78);
  List<Media> res = [];
  bool loading = false, end = false;
  String? err;
  String term = '';
  DiscoverFilter filter = DiscoverFilter.all;
  int page = 0, _seq = 0;
  final glow = ValueNotifier<String?>(null);
  Timer? _t;

  @override
  void initState() {
    super.initState();
    _restart();
  }

  @override
  void dispose() {
    _t?.cancel();
    _q.dispose();
    pages.dispose();
    glow.dispose();
    super.dispose();
  }

  Future<void> _restart() {
    _seq++;
    page = 0;
    end = loading = false;
    err = null;
    return _more(fresh: true);
  }

  Future<void> _more({bool fresh = false}) async {
    if (loading || end || (err != null && !fresh)) return;
    final my = _seq;
    setState(() => loading = true);
    try {
      // A page can hold nothing new (the horror search drops most of it), so look a little further.
      var found = <Media>[];
      for (var tries = 0; tries < 4 && found.isEmpty && !end; tries++) {
        final r = await Tmdb.discover(term, filter, page + 1);
        if (my != _seq || !mounted) return;
        page++;
        final have = fresh ? const <String>{} : {for (final m in res) m.key};
        found = [
          for (final m in r)
            if (!have.contains(m.key)) m
        ];
        // TMDB stops at page 500, and an unfiltered empty page is the last one.
        if (page >= 500 || (r.isEmpty && filter != DiscoverFilter.horror) || (r.isEmpty && tries == 3)) end = true;
      }
      res = fresh ? found : [...res, ...found];
      if (fresh) {
        glow.value = res.firstOrNull?.posterUrl;
        if (pages.hasClients) pages.jumpToPage(0);
      }
      err = null;
    } catch (e) {
      if (my != _seq || !mounted) return;
      err = friendly(e);
    }
    setState(() => loading = false);
  }

  void _search(String v) {
    _t?.cancel();
    final t = v.trim();
    if (t.length == 1) return;
    _t = Timer(Duration(milliseconds: t.isEmpty ? 0 : 400), () {
      term = t;
      _restart();
    });
  }

  Widget _card(Media m, int k) {
    final mine = store.find(m) != null;
    return AnimatedBuilder(
      animation: pages,
      builder: (_, child) {
        final p = pages.hasClients && pages.position.haveDimensions ? pages.page ?? 0 : 0.0;
        final d = (p - k).abs().clamp(0.0, 1.0);
        return Transform.scale(scale: 1 - 0.07 * d, child: child);
      },
      child: RepaintBoundary(
        child: Column(children: [
          Expanded(
            child: Center(
              child: DecoratedBox(
                decoration: BoxDecoration(borderRadius: BorderRadius.circular(24), boxShadow: const [BoxShadow(color: Color(0x80000000), blurRadius: 36, offset: Offset(0, 16))]),
                child: AspectRatio(
                  aspectRatio: 2 / 3,
                  child: Bounce(
                    label: 'Open ${m.title}',
                    onTap: () => openTitle(context, m, 'featured', px: 780),
                    child: Hero(tag: 'featured/${m.key}', createRectTween: (a, b) => RectTween(begin: a, end: b), flightShuttleBuilder: (a, b, d, e, f) => posterFlight(a, b, d, e, f, m.posterUrl, 780), child: Cover(m.posterUrl, radius: 24, px: 780)),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 14),
          Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(m.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(18, w: FontWeight.w600, ls: -0.4, h: 1.3)),
                Text(meta(m), maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(14, color: C.ink2, h: 1.4)),
              ]),
            ),
            const SizedBox(width: 10),
            Bounce(
              label: mine ? '${m.title} is in your library' : 'Add ${m.title} to your wishlist',
              onTap: mine ? () => openTitle(context, m, 'featured', px: 780) : () => addToWishlist(context, m),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 260),
                width: 48,
                height: 48,
                decoration: BoxDecoration(shape: BoxShape.circle, color: mine ? const Color(0x33F4B942) : C.gold),
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 260),
                  transitionBuilder: (w, a) => RotationTransition(turns: Tween(begin: 0.75, end: 1.0).animate(a), child: ScaleTransition(scale: a, child: w)),
                  child: Icon(mine ? Icons.check_rounded : Icons.add_rounded, key: ValueKey(mine), size: 26, color: mine ? C.gold : C.onGold),
                ),
              ),
            ),
          ]),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => StoreBuilder((context) {
        final featured = term.isEmpty ? res.take(_featured).toList() : const <Media>[], rest = res.skip(featured.length).toList();
        final scaler = MediaQuery.textScalerOf(context), w = MediaQuery.sizeOf(context).width;
        final cardH = (w * 0.78 - 14) * 1.5;
        return BlurPage(
          'Discover',
          glowOf: glow,
          onRefresh: _restart,
          onNearEnd: _more,
          slivers: [
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: SearchBox(_q, 'Movies and shows', onChanged: _search, onSubmitted: (v) {
                  _t?.cancel();
                  term = v.trim();
                  _restart();
                }),
              ),
            ),
            SliverToBoxAdapter(
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.fromLTRB(20, 12, 12, 18),
                child: Row(children: [
                  for (final f in DiscoverFilter.values)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChipPill(f.label, filter == f, () {
                        filter = f;
                        _restart();
                      }),
                    ),
                ]),
              ),
            ),
            if (err != null && res.isEmpty)
              SliverToBoxAdapter(child: EmptyState(Icons.wifi_off_rounded, 'Can’t reach the catalogue', err!, action: PrimaryButton('Try again', height: 50, fontSize: 15, onTap: _restart)))
            else if (res.isEmpty && loading)
              const SkeletonGrid()
            else if (res.isEmpty)
              const SliverToBoxAdapter(child: EmptyState(Icons.search_off_rounded, 'Nothing found', 'Try another title or a different filter.'))
            else ...[
              if (featured.isNotEmpty)
                SliverToBoxAdapter(
                  child: SizedBox(
                    height: cardH.clamp(200, 520) + 14 + (scaler.scale(18) * 1.3 + scaler.scale(14) * 1.4 + 6).clamp(48, 200),
                    child: PageView.builder(
                      controller: pages,
                      clipBehavior: Clip.none,
                      itemCount: featured.length,
                      onPageChanged: (v) => glow.value = featured[v].posterUrl,
                      itemBuilder: (_, k) => Padding(padding: const EdgeInsets.symmetric(horizontal: 7), child: _card(featured[k], k)),
                    ),
                  ),
                ),
              if (featured.isNotEmpty && rest.isNotEmpty) SliverToBoxAdapter(child: Padding(padding: const EdgeInsets.fromLTRB(20, 32, 20, 14), child: Text('More this week', style: ts(20, w: FontWeight.w600, ls: -0.4)))),
              SliverPadding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                sliver: SliverGrid.builder(gridDelegate: posterGrid(context), itemCount: rest.length, itemBuilder: (_, k) => PosterCard(rest[k], 'found', key: ValueKey(rest[k].key))),
              ),
              if (loading) const SliverToBoxAdapter(child: Padding(padding: EdgeInsets.all(24), child: Center(child: SizedBox.square(dimension: 24, child: CircularProgressIndicator(strokeWidth: 2.4))))),
              if (err != null)
                SliverToBoxAdapter(
                    child: Padding(
                        padding: const EdgeInsets.all(20),
                        child: OutlineBtn('Couldn’t load more. Try again', onTap: () {
                          err = null;
                          _more();
                        }))),
            ],
          ],
        );
      });
}
