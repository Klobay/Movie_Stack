import 'package:flutter/material.dart';
import 'home_screens.dart';
import 'models.dart';
import 'motion.dart';
import 'store.dart';
import 'theme.dart';
import 'title_screen.dart';
import 'widgets.dart';

SliverGridDelegate posterGrid(BuildContext c) => const SliverGridDelegateWithMaxCrossAxisExtent(maxCrossAxisExtent: 150, crossAxisSpacing: 10, mainAxisSpacing: 10, childAspectRatio: 2 / 3);

class LibraryScreen extends StatefulWidget {
  const LibraryScreen({super.key});
  @override
  State<LibraryScreen> createState() => _LibraryState();
}

class _LibraryState extends State<LibraryScreen> {
  final pages = PageController();
  final at = ValueNotifier(0), glow = ValueNotifier<String?>(null);
  List<Media> next = const [];

  @override
  void dispose() {
    pages.dispose();
    at.dispose();
    glow.dispose();
    super.dispose();
  }

  void _turned(int v) {
    at.value = v;
    glow.value = next.elementAtOrNull(v)?.posterUrl ?? store.recentlyWatched.firstOrNull?.posterUrl;
  }

  void _all(LibraryQuery q, {bool search = false}) => Navigator.of(context).push(titleRoute(AllTitlesScreen(q, search: search)));

  /// What you're partway through, then the newest things on your wishlist.
  List<Media> get _upNext => [
        ...store.items.where((m) => m.status == WatchStatus.watching && (!m.isTv || m.seasons == null || store.next(m) != null)),
        ...store.items.where((m) => m.status == WatchStatus.wishlist).take(5),
      ].take(8).toList();

  Widget _nextCard(Media m) {
    final next = store.next(m), watching = m.status == WatchStatus.watching;
    final episode = m.isTv && watching ? next : null;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: DecoratedBox(
        decoration: BoxDecoration(borderRadius: BorderRadius.circular(24), boxShadow: const [BoxShadow(color: Color(0x66000000), blurRadius: 28, offset: Offset(0, 12))]),
        child: Stack(fit: StackFit.expand, children: [
          Bounce(
            label: 'Open ${m.title}',
            onTap: () => openTitle(context, m, 'next', px: 500),
            child: Stack(fit: StackFit.expand, children: [
              Hero(tag: 'next/${m.key}', createRectTween: (a, b) => RectTween(begin: a, end: b), flightShuttleBuilder: (a, b, d, e, f) => posterFlight(a, b, d, e, f, m.posterUrl, 500), child: Cover(m.posterUrl, radius: 24, px: 500)),
              DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(color: const Color(0x29FFFFFF), width: 0.6),
                  gradient: const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0x000A0C0E), Color(0xE60A0C0E)], stops: [0.25, 1]),
                ),
              ),
            ]),
          ),
          Positioned(
            left: 18,
            right: 14,
            bottom: 14,
            child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Expanded(
                child: IgnorePointer(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(watching ? (episode != null ? 'Next: ${episodeName(episode)}' : 'Watching') : 'On your wishlist', maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(13, color: C.ink2, w: FontWeight.w500)),
                    Text(m.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: ts(m.title.length > 18 ? 19 : 24, w: FontWeight.w700, ls: -0.6, h: 1.2)),
                  ]),
                ),
              ),
              const SizedBox(width: 10),
              Bounce(
                label: episode != null ? 'Mark ${episodeName(episode)} as seen' : 'Mark ${m.title} as watched',
                onTap: () => episode != null ? markEpisodes(context, m, [episode], true) : markWatched(context, m),
                child: Container(
                  constraints: const BoxConstraints(minHeight: 46),
                  padding: const EdgeInsets.fromLTRB(12, 8, 16, 8),
                  decoration: BoxDecoration(color: C.ink, borderRadius: BorderRadius.circular(23)),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    const Icon(Icons.check_rounded, size: 20, color: C.onGold),
                    const SizedBox(width: 5),
                    Text('Mark seen', textScaler: MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.3), style: ts(14, color: C.onGold, w: FontWeight.w600)),
                  ]),
                ),
              ),
            ]),
          ),
        ]),
      ),
    );
  }

  Widget _rail(String title, int count, List<Media> list, LibraryQuery q, int order) => SliverToBoxAdapter(
        child: Entrance(
          index: order,
          child: Padding(
            padding: const EdgeInsets.only(top: 24),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Bounce(
                  onTap: () => _all(q),
                  label: '$title, $count, see all',
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 44),
                    child: Row(children: [
                      Flexible(child: Text(title, style: ts(20, w: FontWeight.w600, ls: -0.4))),
                      const SizedBox(width: 7),
                      Text('$count', style: ts(15, color: C.muted, w: FontWeight.w500)),
                      const Icon(Icons.chevron_right_rounded, size: 21, color: C.muted),
                    ]),
                  ),
                ),
              ),
              SizedBox(
                height: 186,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  itemCount: list.length > 15 ? 15 : list.length,
                  separatorBuilder: (_, __) => const SizedBox(width: 10),
                  itemBuilder: (_, i) => PosterCard(list[i], title, width: 124, key: ValueKey(list[i].key)),
                ),
              ),
            ]),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) => StoreBuilder((context) {
        final all = store.items;
        if (all.isEmpty) {
          return BlurPage('Library', onRefresh: store.load, slivers: [
            if (store.loading) const SkeletonGrid() else if (store.error != null) SliverToBoxAdapter(child: EmptyState(Icons.wifi_off_rounded, 'Can’t load your library', store.error!, action: PrimaryButton('Try again', height: 50, fontSize: 15, onTap: store.load))) else SliverToBoxAdapter(child: EmptyState(Icons.movie_filter_outlined, 'Your library is empty', 'Find something you’ve seen or want to see, and add it.', action: PrimaryButton('Discover titles', height: 50, fontSize: 15, onTap: () => goToTab(context, 1)))),
          ]);
        }
        next = _upNext;
        final watched = store.recentlyWatched;
        final watching = all.where((m) => m.status == WatchStatus.watching).toList();
        final wish = all.where((m) => m.status == WatchStatus.wishlist).toList();
        final best = const LibraryQuery(sort: SortBy.rating).apply(all.where((m) => m.rating != null).toList());
        final shows = all.where((m) => m.isTv).length, horror = all.where((m) => m.horror).length;
        final page = at.value.clamp(0, next.isEmpty ? 0 : next.length - 1);
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _turned(page);
        });
        var n = 1;
        return BlurPage(
          'Library',
          glowOf: glow,
          onRefresh: store.load,
          actions: [GlassButton(Icons.search_rounded, 'Search your titles', () => _all(const LibraryQuery(), search: true))],
          slivers: [
            if (next.isNotEmpty)
              SliverToBoxAdapter(
                child: SizedBox(
                  height: 190 + MediaQuery.textScalerOf(context).scale(22),
                  child: PageView.builder(controller: pages, clipBehavior: Clip.none, itemCount: next.length, onPageChanged: _turned, itemBuilder: (_, k) => RepaintBoundary(child: _nextCard(next[k]))),
                ),
              ),
            if (next.length > 1)
              SliverToBoxAdapter(
                child: ExcludeSemantics(
                  child: Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: ValueListenableBuilder(
                      valueListenable: at,
                      builder: (_, i, __) => Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                        for (var k = 0; k < next.length; k++)
                          AnimatedContainer(
                            duration: const Duration(milliseconds: 200),
                            curve: Curves.easeOut,
                            margin: const EdgeInsets.symmetric(horizontal: 3),
                            width: k == i ? 18 : 6,
                            height: 6,
                            decoration: BoxDecoration(color: k == i ? C.gold : const Color(0x40FFFFFF), borderRadius: BorderRadius.circular(3)),
                          ),
                      ]),
                    ),
                  ),
                ),
              ),
            SliverToBoxAdapter(
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.fromLTRB(20, 18, 12, 0),
                child: Row(children: [
                  for (final (label, count, q) in [
                    ('All', all.length, const LibraryQuery()),
                    ('Watched', watched.length, const LibraryQuery(status: WatchStatus.watched)),
                    ('Wishlist', wish.length, const LibraryQuery(status: WatchStatus.wishlist)),
                    ('TV shows', shows, const LibraryQuery(type: MediaType.tv)),
                    ('Horror', horror, const LibraryQuery(horror: true)),
                  ])
                    if (count > 0) Padding(padding: const EdgeInsets.only(right: 8), child: ChipPill('$label  $count', false, () => _all(q))),
                ]),
              ),
            ),
            // One show is already the card at the top.
            if (watching.length > 1) _rail('Watching', watching.length, watching, const LibraryQuery(status: WatchStatus.watching), n++),
            if (wish.isNotEmpty) _rail('Wishlist', wish.length, wish, const LibraryQuery(status: WatchStatus.wishlist), n++),
            if (watched.isNotEmpty) _rail('Recently watched', watched.length, watched, const LibraryQuery(status: WatchStatus.watched), n++),
            if (best.isNotEmpty) _rail('Your top rated', best.length, best, const LibraryQuery(sort: SortBy.rating), n++),
          ],
        );
      });
}

class AllTitlesScreen extends StatefulWidget {
  final LibraryQuery query;
  final bool search;
  const AllTitlesScreen(this.query, {super.key, this.search = false});
  @override
  State<AllTitlesScreen> createState() => _AllTitlesState();
}

class _AllTitlesState extends State<AllTitlesScreen> {
  final text = TextEditingController();
  late LibraryQuery q = widget.query;
  @override
  void dispose() {
    text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Recede(
        child: Scaffold(
          backgroundColor: C.bg,
          body: BackdropGroup(
            child: StoreBuilder((context) {
              final list = q.apply(store.items), base = store.items.where(q.matches).toList();
              return BlurPage(
                'All titles',
                back: true,
                glow: list.firstOrNull?.posterUrl,
                actions: [
                  GlassButton(Icons.tune_rounded, 'Sort and filter', active: q.filtered, () => showSheet<void>(context, (_) => _FilterSheet(q, (v) => setState(() => q = v)))),
                ],
                slivers: [
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      child: SearchBox(text, 'Title or genre', autofocus: widget.search, onChanged: (v) => setState(() => q = q.copyWith(text: v))),
                    ),
                  ),
                  SliverToBoxAdapter(
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.fromLTRB(20, 12, 12, 16),
                      child: Row(children: [
                        for (final s in [null, WatchStatus.watching, WatchStatus.watched, WatchStatus.wishlist])
                          Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: ChipPill('${s?.label ?? 'All'}  ${s == null ? base.length : base.where((m) => m.status == s).length}', q.status == s, () => setState(() => q = q.copyWith(status: () => s))),
                          ),
                      ]),
                    ),
                  ),
                  if (list.isEmpty)
                    SliverToBoxAdapter(
                      child: EmptyState(Icons.search_off_rounded, 'Nothing matches', 'Try another word or fewer filters.',
                          action: OutlineBtn('Clear everything',
                              onTap: () => setState(() {
                                    text.clear();
                                    q = const LibraryQuery();
                                  }))),
                    )
                  else
                    SliverPadding(
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      sliver: SliverGrid.builder(gridDelegate: posterGrid(context), itemCount: list.length, itemBuilder: (_, i) => PosterCard(list[i], 'all', key: ValueKey(list[i].key))),
                    ),
                ],
              );
            }),
          ),
        ),
      );
}

class _FilterSheet extends StatefulWidget {
  final LibraryQuery query;
  final ValueChanged<LibraryQuery> onChanged;
  const _FilterSheet(this.query, this.onChanged);
  @override
  State<_FilterSheet> createState() => _FilterState();
}

class _FilterState extends State<_FilterSheet> {
  late LibraryQuery q = widget.query;
  void _set(LibraryQuery v) {
    setState(() => q = v);
    widget.onChanged(v);
  }

  Widget _group(String title, List<Widget> chips) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(title, style: ts(15, w: FontWeight.w600, color: C.ink2)),
        const SizedBox(height: 10),
        Wrap(spacing: 8, runSpacing: 8, children: chips),
        const SizedBox(height: 22),
      ]);

  @override
  Widget build(BuildContext context) {
    final genres = {for (final m in store.items) ...m.genres}.toList()..sort();
    final n = q.apply(store.items).length;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _group('Sort by', [for (final s in SortBy.values) ChipPill(s.label, q.sort == s, () => _set(q.copyWith(sort: s)))]),
      _group('Show', [
        ChipPill('Movies', q.type == MediaType.movie, () => _set(q.copyWith(type: () => q.type == MediaType.movie ? null : MediaType.movie))),
        ChipPill('TV shows', q.type == MediaType.tv, () => _set(q.copyWith(type: () => q.type == MediaType.tv ? null : MediaType.tv))),
        ChipPill('Horror only', q.horror, () => _set(q.copyWith(horror: !q.horror))),
      ]),
      if (genres.isNotEmpty) _group('Genre', [for (final g in genres) ChipPill(g, q.genre == g, () => _set(q.copyWith(genre: () => q.genre == g ? null : g)))]),
      PrimaryButton(n == 1 ? 'Show 1 title' : 'Show $n titles', onTap: () => Navigator.pop(context)),
      if (q.filtered) ...[const SizedBox(height: 8), OutlineBtn('Reset', onTap: () => _set(LibraryQuery(text: q.text, status: q.status)))],
    ]);
  }
}
