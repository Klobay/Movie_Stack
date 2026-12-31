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
  final pages = PageController(), text = TextEditingController();
  LibraryQuery q = const LibraryQuery();
  final at = ValueNotifier(0), glow = ValueNotifier<String?>(null);
  List<Media> next = const [];

  @override
  void dispose() {
    pages.dispose();
    text.dispose();
    at.dispose();
    glow.dispose();
    super.dispose();
  }

  void _turned(int v) {
    at.value = v;
    glow.value = next.elementAtOrNull(v)?.posterUrl ?? store.recentlyWatched.firstOrNull?.posterUrl;
  }

  void _clear() => setState(() {
        text.clear();
        q = const LibraryQuery();
      });

  /// A list to pick one thing from. Picking closes it.
  void _pick<T>(String title, List<(T, String)> options, T now, ValueChanged<T> onPick) => showSheet<void>(
        context,
        (c) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title, style: ts(20, w: FontWeight.w600, ls: -0.4)),
          const SizedBox(height: 10),
          for (final (v, label) in options)
            InfoRow(label, '', () {
              Navigator.pop(c);
              onPick(v);
            }, chosen: v == now),
        ]),
      );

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

  /// Movies or shows, then where they stand, then the finer choices. They all combine, and each
  /// number is how many titles that choice would show.
  Widget _filters(List<Media> all) {
    int count(LibraryQuery v) => v.apply(all).length;
    final genres = {for (final m in all) ...m.genres}.where((g) => g != 'Horror').toList()..sort();
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        SearchBox(text, 'Search your titles', onChanged: (v) => setState(() => q = q.copyWith(text: v))),
        const SizedBox(height: 12),
        Segmented<MediaType?>([
          for (final (t, label) in const [(null, 'All'), (MediaType.movie, 'Movies'), (MediaType.tv, 'TV shows')]) (t, '$label  ${count(q.copyWith(type: () => t))}', null),
        ], q.type, (t) => setState(() => q = q.copyWith(type: () => t))),
        const SizedBox(height: 8),
        Row(children: [
          for (final (i, s) in const [WatchStatus.watching, WatchStatus.watched, WatchStatus.wishlist].indexed) ...[
            if (i > 0) const SizedBox(width: 8),
            Expanded(child: _StatusTile(s.label, count(q.copyWith(status: () => s)), q.status == s, () => setState(() => q = q.copyWith(status: () => q.status == s ? null : s)))),
          ],
        ]),
        const SizedBox(height: 8),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          clipBehavior: Clip.none,
          child: Row(children: [
            ChipPill('Horror', q.horror, () => setState(() => q = q.copyWith(horror: !q.horror))),
            if (genres.isNotEmpty) ...[
              const SizedBox(width: 8),
              ChipPill(q.genre ?? 'Genre', q.genre != null, () => _pick<String?>('Genre', [(null, 'Any genre'), for (final g in genres) (g, g)], q.genre, (g) => setState(() => q = q.copyWith(genre: () => g))), opens: true),
            ],
            const SizedBox(width: 8),
            ChipPill(q.sort.label, q.sort != SortBy.newest, () => _pick<SortBy>('Sort by', [for (final s in SortBy.values) (s, s.label)], q.sort, (s) => setState(() => q = q.copyWith(sort: s))), opens: true),
          ]),
        ),
        const SizedBox(height: 18),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) => StoreBuilder((context) {
        final all = store.items;
        if (all.isEmpty) {
          return BlurPage('Library', onRefresh: store.load, slivers: [
            if (store.loading) const SkeletonGrid() else if (store.error != null) SliverToBoxAdapter(child: EmptyState(Icons.wifi_off_rounded, 'Can’t load your library', store.error!, action: PrimaryButton('Try again', height: 50, fontSize: 15, onTap: store.load))) else SliverToBoxAdapter(child: EmptyState(Icons.movie_filter_outlined, 'Your library is empty', 'Find something you’ve seen or want to see, and add it.', action: PrimaryButton('Discover titles', height: 50, fontSize: 15, onTap: () => goToTab(context, 1)))),
          ]);
        }
        final list = q.apply(all, watched: store.recentlyWatched);
        // The card for what's next makes room for the results as soon as something is picked.
        next = q.active ? const [] : _upNext;
        final page = at.value.clamp(0, next.isEmpty ? 0 : next.length - 1);
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          at.value = page;
          glow.value = (next.elementAtOrNull(page) ?? list.firstOrNull)?.posterUrl;
        });
        return BlurPage(
          'Library',
          glowOf: glow,
          onRefresh: store.load,
          actions: [if (q.active) GlassButton(Icons.filter_alt_off_outlined, 'Clear filters', _clear)],
          slivers: [
            SliverToBoxAdapter(child: _filters(all)),
            if (next.isNotEmpty)
              SliverToBoxAdapter(
                child: SizedBox(
                  height: 148 + MediaQuery.textScalerOf(context).scale(22),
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
            if (next.isNotEmpty) const SliverToBoxAdapter(child: SizedBox(height: 20)),
            if (list.isEmpty)
              SliverToBoxAdapter(child: EmptyState(Icons.search_off_rounded, 'Nothing matches', 'No title in your library fits all of this.', action: OutlineBtn('Clear filters', onTap: _clear)))
            else
              SliverPadding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                sliver: SliverGrid.builder(gridDelegate: posterGrid(context), itemCount: list.length, itemBuilder: (_, i) => PosterCard(list[i], 'all', key: ValueKey(list[i].key))),
              ),
          ],
        );
      });
}

/// Watching, Watched or Wishlist. Tapping the chosen one again lets go of it.
class _StatusTile extends StatelessWidget {
  final String label;
  final int count;
  final bool selected;
  final VoidCallback onTap;
  const _StatusTile(this.label, this.count, this.selected, this.onTap);
  @override
  Widget build(BuildContext context) => Bounce(
        onTap: onTap,
        selected: selected,
        label: '$label, $count',
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOut,
          constraints: const BoxConstraints(minHeight: 60),
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 7),
          decoration: BoxDecoration(color: selected ? C.ink : const Color(0x17FFFFFF), borderRadius: BorderRadius.circular(18)),
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            Text('$count', style: ts(19, w: FontWeight.w700, color: selected ? C.onGold : C.ink, h: 1.2)),
            FittedBox(fit: BoxFit.scaleDown, child: Text(label, maxLines: 1, style: ts(13, w: FontWeight.w500, color: selected ? C.onGold : C.ink2))),
          ]),
        ),
      );
}
