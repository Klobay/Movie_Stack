import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:moviestack/models.dart';
import 'package:moviestack/services.dart';
import 'package:moviestack/store.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_server.dart';

void main() {
  final server = FakeServer();
  const titanic = Media(tmdbId: 597, title: 'Titanic', runtime: 194);
  const dark = Media(tmdbId: 9, type: MediaType.tv, title: 'Dark', seasons: {1: 2, 2: 1});
  late CollectionStore s;

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await server.start();
  });
  setUp(() async {
    server.reset();
    SharedPreferences.setMockInitialValues({});
    s = CollectionStore();
  });

  Future<void> open() async {
    await s.load();
    await s.settled;
  }

  /// A new run of the app on the same phone.
  Future<void> reopen() async {
    await s.settled;
    await pumpEventQueue();
    s = CollectionStore();
    await open();
  }

  test('adding a title never wipes a rating the app has not loaded', () async {
    server
      ..title(597, rating: 9)
      ..broken = true;
    await open();
    expect(s.items, isEmpty);
    expect(s.error, isNotNull);
    s.add(titanic);
    await s.settled;
    expect(server.row(597)['personal_rating'], 9);
    expect(server.row(597)['status'], 'watched');
    server.broken = false;
    await open();
    expect(s.find(titanic)!.rating, 9);
  });

  test('changing one thing sends only that thing', () async {
    server.title(597, rating: 9);
    await open();
    server.row(597)['personal_rating'] = 7; // changed on another phone
    s.setStatus(titanic, WatchStatus.watching);
    await s.settled;
    expect(server.row(597)['personal_rating'], 7);
    expect(server.row(597)['status'], 'watching');
  });

  test('changes made offline survive a restart and are sent later', () async {
    server.title(1, title: 'Alien');
    await open();
    server.down = true;
    s.markWatched(titanic, rating: 8.5);
    s.setNote(titanic, 'iceberg');
    await reopen();
    expect(s.offline, isTrue);
    expect(s.items.map((m) => m.title), ['Titanic', 'Alien']);
    expect(s.find(titanic)!.rating, 8.5);
    expect(server.tables['user_titles'], hasLength(1));

    server.down = false;
    await open();
    expect(s.offline, isFalse);
    expect(s.queue, isEmpty);
    expect(server.row(597), containsPair('personal_rating', 8.5));
    expect(server.row(597), containsPair('note', 'iceberg'));
    expect(server.tables['watch_log'], hasLength(1));
    expect(s.find(titanic)!.runtime, 194, reason: 'running times are kept on the phone');
  });

  test('a change is kept when the database times out', () async {
    server
      ..title(597)
      ..slow = true;
    await open();
    s.rate(titanic, 8);
    await s.settled;
    expect(s.queue, hasLength(1));
    server.slow = false;
    await open();
    expect(s.queue, isEmpty);
    expect(server.row(597)['personal_rating'], 8);
  });

  test('works before the new tables exist, and sends everything once they do', () async {
    server
      ..migrated = false
      ..title(9, type: 'tv', status: 'watching', title: 'Dark');
    await open();
    expect(s.needsMigration, isTrue);
    s.learn(dark);
    s.setEpisodes(dark, [(1, 1)], true);
    s.setNote(dark, 'time');
    s.rate(dark, 9);
    await s.settled;
    expect(server.row(9)['personal_rating'], 9, reason: 'held changes must not block the others');
    await reopen();
    expect(s.seen(dark), {(1, 1)});
    expect(s.find(dark)!.note, 'time');

    server.migrated = true;
    await open();
    expect(s.needsMigration, isFalse);
    expect(s.queue, isEmpty);
    expect(server.tables['episode_watches'], hasLength(1));
    expect(server.row(9)['note'], 'time');
    expect(s.seen(dark), {(1, 1)});
  });

  test('episodes move a show from wishlist to watching to watched', () async {
    await open();
    s.add(dark);
    expect(s.next(dark), (1, 1));
    expect(s.setEpisodes(dark, [(1, 1)], true).done, isFalse);
    expect(s.find(dark)!.status, WatchStatus.watching);
    expect(s.next(dark), (1, 2));
    expect(s.setEpisodes(dark, [(1, 2), (2, 1)], true).done, isTrue);
    expect(s.find(dark)!.status, WatchStatus.watched);
    expect(s.next(dark), isNull);
    expect(s.watches(dark), hasLength(1));
    s.setEpisodes(dark, [(2, 1)], false);
    expect(s.find(dark)!.status, WatchStatus.watching);
    expect(s.next(dark), (2, 1));
    await s.settled;
    expect(server.tables['episode_watches'], hasLength(2));
    expect(server.row(9)['status'], 'watching');
  });

  test('undo puts everything back', () async {
    server.title(9, type: 'tv', status: 'watching', rating: 6, title: 'Dark');
    await open();
    s.learn(dark);
    s.setEpisodes(dark, [(1, 1)], true);
    s.markWatched(dark, rating: 9)();
    await s.settled;
    expect(s.seen(dark), {(1, 1)});
    expect(s.watches(dark), isEmpty);
    expect(server.row(9)['status'], 'watching');
    expect(server.row(9)['personal_rating'], 6);
    expect(server.tables['watch_log'], isEmpty);
    s.markWatched(titanic)();
    await s.settled;
    expect(s.find(titanic), isNull);
    expect(server.tables['user_titles'], hasLength(1));
  });

  test('undoing an episode puts back the status, and only that episode', () async {
    await open();
    s.add(dark);
    s.setEpisodes(dark, [(1, 1)], true);
    s.setEpisodes(dark, [(1, 1), (1, 2), (2, 1)], true).undo();
    expect(s.seen(dark), {(1, 1)});
    expect(s.find(dark)!.status, WatchStatus.watching);
    expect(s.watches(dark), isEmpty);
    await s.settled;
    expect(server.tables['episode_watches'], hasLength(1));
  });

  test('unsent changes from version 2.0.0 are still sent', () async {
    server.title(597);
    SharedPreferences.setMockInitialValues({
      'library:u1': jsonEncode({
        'items': [titanic.copyWith(status: WatchStatus.watched, rating: 9).toCache('u1')],
        'episodes': <String, Object>{},
        'log': <Object>[],
        'queue': [
          {'type': 'movie', 'id': 597, 'op': 'set', 'set': {'personal_rating': 9}}
        ],
      })
    });
    await open();
    expect(server.row(597)['personal_rating'], 9);
    expect(s.queue, isEmpty);
  });

  test('background lookups do not redraw the screens for every title', () async {
    for (var i = 0; i < 30; i++) {
      server
        ..title(100 + i)
        ..tmdb['movie/${100 + i}'] = {'id': 100 + i, 'title': 'T', 'runtime': 100};
    }
    await open();
    var redraws = 0;
    s.addListener(() => redraws++);
    await Future<void>.delayed(const Duration(milliseconds: 3400));
    expect(s.items.every((m) => m.runtime == 100), isTrue);
    expect(redraws, lessThan(4));
  });

  test('removing a title removes its episodes and dates', () async {
    await open();
    s.markWatched(dark);
    s.addWatch(dark, DateTime(2020));
    s.remove(dark);
    await s.settled;
    expect(server.tables.values.every((t) => t.isEmpty), isTrue);
    expect(s.log, isEmpty);
    expect(s.seen(dark), isEmpty);
  });

  test('removed before the tables exist, then added again', () async {
    server.migrated = false;
    await open();
    s.markWatched(dark);
    await s.settled;
    s.remove(dark);
    s.add(dark);
    await s.settled;
    server.migrated = true;
    await open();
    expect(s.seen(dark), isEmpty);
    expect(s.watches(dark), isEmpty);
    expect(s.find(dark)!.status, WatchStatus.wishlist);
  });

  test('loads more than one page of titles', () async {
    for (var i = 0; i < 2300; i++) {
      server.title(i + 1);
    }
    await open();
    expect(s.items.map((m) => m.key).toSet(), hasLength(2300));
  });

  test('last watched comes first', () async {
    await open();
    s.markWatched(titanic);
    s.markWatched(const Media(tmdbId: 2, title: 'Two'));
    s.addWatch(const Media(tmdbId: 2, title: 'Two'), DateTime(2090));
    expect(s.recentlyWatched.map((m) => m.title), ['Two', 'Titanic']);
    s.addWatch(titanic, DateTime(2091));
    expect(s.recentlyWatched.map((m) => m.title), ['Titanic', 'Two']);
  });

  test('running times and seasons are looked up through Supabase when the app has no key', () async {
    server
      ..title(597)
      ..tmdb['movie/597'] = {'id': 597, 'title': 'Titanic', 'runtime': 194, 'genres': [{'id': 27, 'name': 'Horror'}]};
    await open();
    await Future<void>.delayed(const Duration(milliseconds: 3200));
    await s.settled;
    expect(s.find(titanic)!.runtime, 194);
    expect(server.row(597)['is_horror'], isTrue);
    expect(Env.tmdbKey, isEmpty);
  });
}
