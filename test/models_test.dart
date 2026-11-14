import 'package:flutter_test/flutter_test.dart';
import 'package:moviestack/models.dart';

void main() {
  const a = Media(tmdbId: 1, title: 'A', status: WatchStatus.watched, horror: true, releaseDate: '2019-08-27');
  const b = Media(tmdbId: 2, title: 'B', type: MediaType.tv, status: WatchStatus.wishlist);

  test('filter by status and horror', () {
    expect(filterMedia([a, b], WatchStatus.watched, false), [a]);
    expect(filterMedia([a, b], null, true), [a]);
    expect(filterMedia([a, b], WatchStatus.wishlist, true), isEmpty);
    expect(countStatus([a, b], null), 2);
    expect(countStatus([a, b], WatchStatus.wishlist), 1);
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
    expect(Media.fromRow({...row, 'id': 'x'}).entryId, 'x');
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
    expect(DiscoverFilter.values.map((f) => f.label), ['All', 'Movies', 'TV Shows', 'Horror']);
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
