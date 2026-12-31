import 'package:flutter_test/flutter_test.dart';
import 'package:moviestack/models.dart';

void main() {
  const a = Media(tmdbId: 1, title: 'A', status: WatchStatus.watched, horror: true, releaseDate: '2019-08-27');
  const b = Media(tmdbId: 2, title: 'B', type: MediaType.tv, status: WatchStatus.wishlist);
  const c = Media(tmdbId: 3, title: 'C', genres: ['Drama']);

  test('filter by status, horror, type, genre and text', () {
    const list = [a, b];
    expect(const LibraryQuery(status: WatchStatus.watched).apply(list), [a]);
    expect(const LibraryQuery(horror: true).apply(list), [a]);
    expect(const LibraryQuery(status: WatchStatus.wishlist, horror: true).apply(list), isEmpty);
    expect(const LibraryQuery(type: MediaType.tv).apply(list), [b]);
    expect(const LibraryQuery(sort: SortBy.watched).apply(const [a, b, c], watched: const [c, a]), [c, a, b]);
    expect(const LibraryQuery(genre: 'Drama').apply(const [a, c]), [c]);
    expect(const LibraryQuery(text: ' DRA ').apply(const [a, c]), [c]);
  });

  test('sorting puts titles without the value last', () {
    const x = Media(tmdbId: 1, title: 'b', rating: 5, runtime: 100, addedAt: '2026-01-01', releaseDate: '2001');
    const y = Media(tmdbId: 2, title: 'A', rating: 9, runtime: 0, addedAt: '2026-01-02', releaseDate: '1999');
    const z = Media(tmdbId: 3, title: 'c', runtime: 90, addedAt: '2026-01-03');
    List<int> order(SortBy s) => LibraryQuery(sort: s).apply(const [x, y, z]).map((m) => m.tmdbId).toList();
    expect(order(SortBy.newest), [3, 2, 1]);
    expect(order(SortBy.rating), [2, 1, 3]);
    expect(order(SortBy.year), [1, 2, 3]);
    expect(order(SortBy.title), [2, 1, 3]);
    expect(order(SortBy.longest), [1, 3, 2]);
    expect(order(SortBy.shortest), [3, 1, 2]);
  });

  test('only aired episodes count', () {
    final m = Media.fromTmdb({
      'id': 1, 'name': 'Show',
      'last_episode_to_air': {'season_number': 2, 'episode_number': 3},
      'seasons': [
        {'season_number': 0, 'episode_count': 9},
        {'season_number': 1, 'episode_count': 2},
        {'season_number': 2, 'episode_count': 8},
        {'season_number': 3, 'episode_count': 8},
      ],
    }, MediaType.tv);
    expect(m.seasons, {1: 2, 2: 3});
    expect(nextEpisode(m, {}), (1, 1));
    expect(nextEpisode(m, {(2, 1)}), (2, 2), reason: 'carries on from the furthest one seen');
    expect(nextEpisode(m, {(2, 3)}), isNull);
  });

  test('the phone copy keeps everything', () {
    final m = Media.fromRow(b.copyWith(note: 'n', runtime: 3, seasons: {1: 2}, rating: 4.5).toCache('u'));
    expect((m.note, m.runtime, m.rating, m.status), ('n', 3, 4.5, WatchStatus.wishlist));
    expect(m.seasons, {1: 2});
  });

  test('places to watch: five at most, free first, no repeats', () {
    Map<String, dynamic> p(String n) => {'provider_name': n, 'logo_path': '/l.jpg'};
    final o = parseWatchOptions({
      'results': {
        'US': {
          'link': 'https://www.themoviedb.org/movie/1/watch',
          'flatrate': [p('Netflix'), p('Max')],
          'rent': [p('Apple TV'), p('Google Play Movies')],
          'buy': [p('Apple TV'), p('Fandango')],
          'ads': [p('Tubi TV')],
        },
        'EG': {'link': 'x'},
      }
    }, 'Maze & Runner');
    expect(o.keys, ['US']);
    expect(o['US']!.map((x) => x.name), ['Tubi TV', 'Netflix', 'Max', 'Apple TV', 'Google Play Movies']);
    expect(o['US']![1].url, 'https://www.netflix.com/search?q=Maze%20%26%20Runner');
    expect(o['US']![2].url, 'https://www.themoviedb.org/movie/1/watch');
    expect(parseWatchOptions(null, 'x'), isEmpty);
  });

  test('days read naturally', () {
    final now = DateTime(2026, 3, 1, 23);
    expect(niceDay('2026-03-01', now: now), 'Today');
    expect(niceDay('2026-02-28', now: now), 'Yesterday');
    expect(niceDay('2025-12-09', now: now), '9 Dec 2025');
  });

  test('year, status and type parsing', () {
    expect(a.year, '2019');
    expect(b.year, '—');
    expect(WatchStatus.parse('watching'), WatchStatus.watching);
    expect(WatchStatus.parse('nope'), isNull);
    expect(MediaType.parse('tv'), MediaType.tv);
    expect(MediaType.parse(null), MediaType.movie);
  });

  test('TMDB movie json maps to Media and detects horror from genre ids', () {
    final m = Media.fromTmdb({
      'id': 5,
      'title': 'Hereditary',
      'release_date': '2018-06-08',
      'poster_path': '/abc.jpg',
      'overview': 'A family.',
      'genre_ids': [27, 18],
    }, MediaType.movie);
    expect(m.title, 'Hereditary');
    expect(m.posterUrl, 'https://image.tmdb.org/t/p/w500/abc.jpg');
    expect(m.genres, ['Horror', 'Drama']);
    expect(m.horror, isTrue);
    expect(m.saved, isFalse);
  });

  test('TMDB tv json uses name and first_air_date, detail genres win', () {
    final m = Media.fromTmdb({
      'id': 9,
      'name': 'Dark',
      'first_air_date': '2017-12-01',
      'genres': [
        {'id': 18, 'name': 'Drama'}
      ],
    }, MediaType.tv);
    expect(m.title, 'Dark');
    expect(m.year, '2017');
    expect(m.genres, ['Drama']);
    expect(m.horror, isFalse);
    expect(m.posterUrl, isNull);
  });

  test('row mapping keeps status key, type and rating', () {
    final row = a.copyWith(rating: 8.5).toRow('user-1');
    expect(row['status'], 'watched');
    expect(row['media_type'], 'movie');
    expect(row['tmdb_id'], 1);
    expect(row['personal_rating'], 8.5);
    expect(Media.fromRow({...row}).rating, 8.5);
  });

  test('copyWith can clear the rating', () {
    expect(a.copyWith(rating: 5).copyWith(clearRating: true).rating, isNull);
  });

  test('validators', () {
    expect(validateEmail('x@y.co'), isNull);
    expect(validateEmail('nope'), isNotNull);
    expect(validatePassword('short'), isNotNull);
    expect(validatePassword('longenough'), isNull);
    expect(validateNickname('Al'), isNull);
    expect(validateNickname('A'), isNotNull);
  });

  test('discover filters expose labels', () {
    expect(DiscoverFilter.values.map((f) => f.label), ['All', 'Movies', 'TV shows', 'Horror']);
  });

  test('TV horror is detected from TMDB keywords', () {
    final m = Media.fromTmdb({
      'id': 11,
      'name': 'The Haunting',
      'genres': [
        {'id': 18, 'name': 'Drama'}
      ],
      'keywords': {
        'results': [
          {'id': 1, 'name': 'supernatural horror'}
        ]
      },
    }, MediaType.tv);
    expect(m.horror, isTrue);
  });
}
