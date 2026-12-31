import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'models.dart';
import 'services.dart';

typedef Op = Map<String, dynamic>;
typedef Undo = void Function();

/// The library. Every change is applied on the phone at once, saved there, and sent to
/// Supabase in order as soon as it can be. Nothing waits for the network.
///
/// A change is an [Op]. The same [_apply] runs when the change is made and again on top of
/// fresh server rows, so a refresh never undoes something that has not been sent yet.
class CollectionStore extends ChangeNotifier {
  List<Media> items = [];
  Map<int, Set<Episode>> episodes = {};
  List<WatchEntry> log = [];
  List<Op> queue = [];

  bool loading = false, offline = false;

  /// True until supabase/migrations/002_tracking.sql has been run.
  bool needsMigration = false;
  String? error;
  String? _uid;

  // Loads and sends run one at a time.
  Future<void> _tail = Future.value();
  Future<void> _lock(Future<void> Function() f) => _tail = _tail.then((_) => f()).catchError((Object e) {
        debugPrint('store: $e');
      });

  // Looked up by every poster on screen, so kept until the library changes.
  List<Media>? _indexed;
  Map<String, Media> _index = const {};
  Media? find(Media m) {
    if (!identical(_indexed, items)) {
      _indexed = items;
      _index = {for (final x in items) x.key: x};
    }
    return _index[m.key];
  }

  Set<Episode> seen(Media m) => m.isTv ? episodes[m.tmdbId] ?? const {} : const {};
  Episode? next(Media m) => m.isTv ? nextEpisode(m, seen(m)) : null;
  List<WatchEntry> watches(Media m) => log.where((w) => w.mediaKey == m.key).toList()..sort((a, b) => b.day.compareTo(a.day));
  int count(WatchStatus s) => items.where((m) => m.status == s).length;

  /// Watched titles, latest watch first, then the ones without a date.
  List<Media> get recentlyWatched {
    if (identical(_recentFor.$1, items) && identical(_recentFor.$2, log)) return _recent;
    _recentFor = (items, log);
    return _recent = _sortRecent();
  }

  (List<Media>?, List<WatchEntry>?) _recentFor = (null, null);
  List<Media> _recent = const [];
  List<Media> _sortRecent() {
    final day = <String, String>{};
    for (final w in log) {
      if (w.day.compareTo(day[w.mediaKey] ?? '') > 0) day[w.mediaKey] = w.day;
    }
    final out = items.where((m) => m.status == WatchStatus.watched).toList();
    final order = {for (final (i, m) in out.indexed) m.key: i};
    return out
      ..sort((a, b) {
        final c = (day[b.key] ?? '').compareTo(day[a.key] ?? '');
        return c != 0 ? c : order[a.key]!.compareTo(order[b.key]!);
      });
  }

  // ---- On this phone

  String get _slot => 'library:$_uid';
  String get _queueSlot => 'queue:$_uid';
  Timer? _saving;

  /// Unsent changes are written at once. They can rebuild the rest, which follows when things are quiet.
  Future<void> _persist() async {
    final uid = _uid;
    if (uid == null) return;
    _saving?.cancel();
    _saving = Timer(const Duration(milliseconds: 700), () => unawaited(saveNow()));
    await (await SharedPreferences.getInstance()).setString('queue:$uid', jsonEncode(queue));
  }

  /// Writes the whole library to the phone.
  Future<void> saveNow() async {
    _saving?.cancel();
    _saving = null;
    final uid = _uid;
    if (uid == null) return;
    final slot = _slot;
    final data = jsonEncode({
      'items': [for (final m in items) m.toCache(uid)],
      'episodes': {
        for (final e in episodes.entries)
          '${e.key}': [
            for (final (s, n) in e.value) [s, n]
          ]
      },
      'log': [
        for (final w in log) [w.id, w.mediaKey, w.day]
      ],
    });
    await (await SharedPreferences.getInstance()).setString(slot, data);
  }

  Future<void> _restore() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_slot), waiting = prefs.getString(_queueSlot);
    if (raw == null && waiting == null) return;
    try {
      final j = jsonDecode(raw ?? '{"items":[],"episodes":{},"log":[]}') as Map<String, dynamic>;
      // Version 2.0.0 kept unsent changes in the same place as the library.
      final queued = ((waiting == null ? j['queue'] : jsonDecode(waiting)) as List? ?? const []).cast<Op>();
      final made = queue; // changes made while the file was being read
      items = [for (final r in j['items'] as List) Media.fromRow(r as Map<String, dynamic>)];
      episodes = (j['episodes'] as Map).map((k, v) => MapEntry(int.parse('$k'), {for (final e in v as List) (e[0] as int, e[1] as int)}));
      log = [for (final w in j['log'] as List) WatchEntry('${w[0]}', '${w[1]}', '${w[2]}')];
      queue = [...queued, ...made];
      queue.forEach(_apply);
    } catch (e) {
      debugPrint('store: unreadable copy on this phone, loading from the server instead ($e)');
    }
  }

  // ---- Changes

  void _apply(Op op) {
    final id = op['id'] as int, type = MediaType.parse(op['type'] as String?), key = '${type.key}-$id';
    final at = items.indexWhere((m) => m.key == key);
    switch (op['op']) {
      case 'add':
        if (at < 0) {
          items = [
            Media.fromRow({...op['row'] as Map<String, dynamic>, 'runtime': op['runtime'], 'seasons': op['seasons']}),
            ...items
          ];
        }
      case 'set':
        if (at < 0) return;
        final v = op['set'] as Map<String, dynamic>, m = items[at];
        final changed = m.copyWith(
          status: WatchStatus.parse(v['status'] as String?),
          horror: v['is_horror'] as bool?,
          rating: (v['personal_rating'] as num?)?.toDouble(),
          clearRating: v.containsKey('personal_rating') && v['personal_rating'] == null,
          note: v['note'] as String?,
          clearNote: v.containsKey('note') && v['note'] == null,
        );
        items = [...items]..[at] = changed;
      case 'remove':
        items = items.where((m) => m.key != key).toList();
        log = log.where((w) => w.mediaKey != key).toList();
        if (type == MediaType.tv) episodes = {...episodes}..remove(id);
      case 'episodes':
        final list = {for (final e in op['list'] as List) (e[0] as int, e[1] as int)}, have = episodes[id] ?? const <Episode>{};
        episodes = {
          ...episodes,
          id: op['on'] == true ? {...have, ...list} : have.difference(list)
        };
      case 'watch':
        if (log.every((w) => w.id != op['log'])) log = [...log, WatchEntry('${op['log']}', key, '${op['day']}')];
      case 'unwatch':
        log = log.where((w) => w.id != op['log']).toList();
    }
  }

  void _do(Media m, List<Op> ops) {
    for (final op in ops) {
      final o = {'type': m.type.key, 'id': m.tmdbId, ...op};
      _apply(o);
      // A removed title takes its held episodes and dates with it.
      if (op['op'] == 'remove') queue = queue.where((q) => q['held'] != true || q['id'] != o['id'] || q['type'] != o['type']).toList();
      queue = [...queue, o];
    }
    notifyListeners();
    unawaited(_persist());
    unawaited(_lock(_flush));
  }

  Op _add(Media m, WatchStatus s) => {
        'op': 'add',
        'row': m.copyWith(status: s, addedAt: DateTime.now().toUtc().toIso8601String()).toRow(_uid!),
        'runtime': m.runtime,
        'seasons': m.seasons?.map((k, v) => MapEntry('$k', v)),
      };
  static Op _set(Map<String, dynamic> v) => {'op': 'set', 'set': v};
  static Op _episodes(bool on, Iterable<Episode> list) => {
        'op': 'episodes',
        'on': on,
        'list': [
          for (final (s, e) in list) [s, e]
        ]
      };
  static Op _watch(String id, DateTime day) => {'op': 'watch', 'log': id, 'day': dayKey(day)};
  static Op _unwatch(String id) => {'op': 'unwatch', 'log': id};

  static String _uuid() {
    final r = Random.secure(), b = List.generate(16, (_) => r.nextInt(256));
    b[6] = b[6] & 0x0f | 0x40;
    b[8] = b[8] & 0x3f | 0x80;
    final h = b.map((x) => x.toRadixString(16).padLeft(2, '0')).join();
    return '${h.substring(0, 8)}-${h.substring(8, 12)}-${h.substring(12, 16)}-${h.substring(16, 20)}-${h.substring(20)}';
  }

  /// Adds a title that is not in the library. If it turns out the server already has it,
  /// the server's status and rating win.
  void add(Media m, [WatchStatus s = WatchStatus.wishlist]) {
    if (find(m) == null) _do(m, [_add(m, s)]);
  }

  List<Op> _statusOps(Media m, WatchStatus s) => [
        if (find(m) == null) _add(m, s),
        _set({'status': s.key}),
      ];

  Undo setStatus(Media m, WatchStatus s) {
    final before = find(m);
    _do(m, _statusOps(m, s));
    return () => _do(m, [
          before == null ? {'op': 'remove'} : _set({'status': before.status!.key})
        ]);
  }

  Undo markWatched(Media m, {double? rating}) {
    final before = find(m), id = _uuid();
    final unseen = airedEpisodes(find(m) ?? m).where((e) => !seen(m).contains(e)).toList();
    _do(m, [
      ..._statusOps(m, WatchStatus.watched),
      if (rating != null) _set({'personal_rating': rating}),
      if (m.isTv && unseen.isNotEmpty) _episodes(true, unseen),
      _watch(id, DateTime.now()),
    ]);
    return () => _do(m, [
          if (before == null)
            {'op': 'remove'}
          else ...[
            _set({'status': before.status!.key, if (rating != null) 'personal_rating': before.rating}),
            if (m.isTv && unseen.isNotEmpty) _episodes(false, unseen),
            _unwatch(id),
          ]
        ]);
  }

  void rate(Media m, double? rating) => _do(m, [
        _set({'personal_rating': rating})
      ]);
  void setNote(Media m, String? note) => _do(m, [
        _set({'note': (note ?? '').trim().isEmpty ? null : note!.trim()})
      ]);
  void addWatch(Media m, DateTime day) => _do(m, [_watch(_uuid(), day)]);
  void remove(Media m) => _do(m, [
        {'op': 'remove'}
      ]);

  /// Marks episodes seen or not, and moves the show along: started means Watching, caught up means Watched.
  /// [done] is true when this finished the show.
  ({bool done, Undo undo}) setEpisodes(Media m, Iterable<Episode> list, bool on) {
    final now = find(m), before = seen(m), id = _uuid();
    final after = on ? {...before, ...list} : before.difference(list.toSet());
    final all = airedEpisodes(now ?? m);
    final done = on && all.isNotEmpty && all.every(after.contains) && now?.status != WatchStatus.watched;
    final status = done ? WatchStatus.watched : (now?.status == WatchStatus.watched ? (on ? null : WatchStatus.watching) : (on && now?.status != WatchStatus.watching ? WatchStatus.watching : null));
    _do(m, [
      if (now == null) _add(m, status ?? WatchStatus.watching),
      if (status != null) _set({'status': status.key}),
      _episodes(on, list),
      if (done) _watch(id, DateTime.now()),
    ]);
    final changed = (on ? list.where((e) => !before.contains(e)) : list.where(before.contains)).toList();
    return (
      done: done,
      undo: () => _do(m, [
            if (now == null)
              {'op': 'remove'}
            else ...[
              if (status != null) _set({'status': now.status!.key}),
              _episodes(!on, changed),
              if (done) _unwatch(id),
            ]
          ])
    );
  }

  // ---- Server

  static bool _unsent(Object e) => e is SocketException || e is TimeoutException || e is HandshakeException || e is http.ClientException || e is AuthException || (e is PostgrestException && (RegExp(r'^(5\d\d|401|429|(08|40|53|57)[0-9A-Z]{3})$').hasMatch(e.code ?? '') || (e.code ?? '').startsWith('PGRST3') || (e.code ?? '').startsWith('PGRST0')));

  static bool _notSetUp(Object e) => e is PostgrestException && const {'PGRST204', 'PGRST205', '42P01', '42703'}.contains(e.code);

  Future<void> _send(Op op, String uid) async {
    final id = op['id'] as int, type = op['type'] as String;
    Map<String, Object> mine([bool typed = true]) => {'user_id': uid, 'tmdb_id': id, if (typed) 'media_type': type};
    switch (op['op']) {
      case 'add':
        await sb.from('user_titles').upsert({...op['row'] as Map<String, dynamic>, 'user_id': uid}, onConflict: 'user_id,tmdb_id,media_type', ignoreDuplicates: true);
      case 'set':
        await sb.from('user_titles').update(op['set'] as Map<String, dynamic>).match(mine());
      case 'remove':
        await sb.from('user_titles').delete().match(mine());
        try {
          await sb.from('watch_log').delete().match(mine());
          if (type == 'tv') await sb.from('episode_watches').delete().match(mine(false));
        } catch (e) {
          if (!_notSetUp(e)) rethrow; // Nothing to delete there yet.
        }
      case 'episodes':
        final list = [for (final e in op['list'] as List) (e[0] as int, e[1] as int)];
        if (op['on'] == true) {
          await sb.from('episode_watches').upsert([
            for (final (s, e) in list) {...mine(false), 'season': s, 'episode': e}
          ], onConflict: 'user_id,tmdb_id,season,episode', ignoreDuplicates: true);
        } else {
          for (final s in {for (final (s, _) in list) s}) {
            await sb.from('episode_watches').delete().match({...mine(false), 'season': s}).inFilter('episode', [
              for (final (x, e) in list)
                if (x == s) e
            ]);
          }
        }
      case 'watch':
        await sb.from('watch_log').upsert({'id': op['log'], ...mine(), 'watched_on': op['day']}, onConflict: 'id', ignoreDuplicates: true);
      case 'unwatch':
        await sb.from('watch_log').delete().match({'user_id': uid, 'id': '${op['log']}'});
    }
  }

  static const _limit = Duration(seconds: 15);

  Future<void> _flush() async {
    final uid = _uid;
    if (uid == null) return;
    var refused = false;
    while (true) {
      final waiting = queue.where((o) => o['held'] != true).firstOrNull;
      if (waiting == null || uid != _uid) break;
      try {
        await _send(waiting, uid).timeout(_limit);
      } catch (e) {
        if (uid != _uid) return;
        if (_unsent(e)) {
          offline = true;
          notifyListeners();
          return;
        }
        if (_notSetUp(e)) {
          // Kept on the phone until the tables exist, without holding up the rest.
          needsMigration = true;
          waiting['held'] = true;
          continue;
        }
        refused = true;
        error = friendly(e);
      }
      if (uid != _uid) return;
      queue = queue.where((o) => !identical(o, waiting)).toList();
      offline = false;
    }
    await _persist();
    notifyListeners();
    if (refused) await _pull();
  }

  Future<List<Map<String, dynamic>>> _all(String table, List<String> order) async {
    const page = 1000;
    final out = <Map<String, dynamic>>[];
    while (true) {
      var q = sb.from(table).select().order(order.first, ascending: false);
      for (final o in order.skip(1)) {
        q = q.order(o);
      }
      final rows = await q.range(out.length, out.length + page - 1).timeout(_limit);
      out.addAll(rows);
      if (rows.length < page) return out;
    }
  }

  Future<void> _pull() async {
    final uid = _uid;
    if (uid == null) return;
    final rows = await _all('user_titles', ['added_at', 'id']);
    List<Map<String, dynamic>>? eps, watched;
    var missing = rows.isNotEmpty && !rows.first.containsKey('note');
    try {
      eps = await _all('episode_watches', ['tmdb_id', 'season', 'episode']);
      watched = await _all('watch_log', ['watched_on', 'id']);
    } catch (e) {
      if (!_notSetUp(e)) rethrow;
      missing = true;
    }
    if (uid != _uid) return;
    needsMigration = missing;
    final old = {for (final m in items) m.key: m};
    items = [
      for (final r in rows)
        () {
          final m = Media.fromRow(r), was = old[m.key];
          return m.copyWith(runtime: was?.runtime, seasons: was?.seasons, note: r.containsKey('note') ? null : was?.note);
        }()
    ];
    if (eps != null && watched != null) {
      episodes = {};
      for (final e in eps) {
        (episodes[(e['tmdb_id'] as num).toInt()] ??= {}).add(((e['season'] as num).toInt(), (e['episode'] as num).toInt()));
      }
      log = [for (final w in watched) WatchEntry('${w['id']}', '${w['media_type']}-${w['tmdb_id']}', '${w['watched_on']}')];
    }
    queue.forEach(_apply);
    await saveNow();
  }

  /// Shows the copy on this phone at once, then sends what is waiting and refreshes.
  Future<void> load() => _lock(() async {
        final uid = sb.auth.currentUser?.id;
        if (uid == null) return;
        error = null;
        loading = true;
        if (_uid != uid) {
          clear();
          _uid = uid;
          loading = true;
          await _restore();
        }
        notifyListeners();
        try {
          for (final o in queue) {
            o.remove('held');
          }
          await _flush();
          await _pull();
          offline = false;
        } catch (e) {
          if (uid != _uid) return;
          offline = _unsent(e);
          error = friendly(e);
        }
        if (uid != _uid) return;
        loading = false;
        notifyListeners();
        _later?.cancel();
        _later = Timer(const Duration(seconds: 3), () => unawaited(_lookUpFacts(uid)));
      });

  final _asked = <String>{};
  Timer? _later;

  /// Running times, seasons and horror tags come from TMDB, a title at a time. The screens are
  /// told once in a while and not for each title: redrawing them all is what made the app stutter.
  Future<void> _lookUpFacts(String uid) async {
    var sinceSaved = 0;
    for (final key in [for (final m in items) m.key]) {
      final m = items.where((x) => x.key == key).firstOrNull;
      if (uid != _uid) return;
      if (m == null) continue;
      final wanted = m.isTv ? m.seasons == null || m.status == WatchStatus.watching : m.runtime == null;
      if (!wanted || !_asked.add(key)) continue;
      try {
        learn((await Tmdb.detail(m.type, m.tmdbId)).media, quiet: true);
        if (++sinceSaved % 40 == 0) {
          notifyListeners();
          await _persist();
        }
      } catch (e) {
        if (e is NotOnTmdb) continue;
        _asked.remove(key);
        break;
      }
    }
    if (uid == _uid && sinceSaved > 0) {
      notifyListeners();
      await _persist();
    }
  }

  /// Takes in what TMDB says about a title that is already in the library.
  void learn(Media d, {bool quiet = false}) {
    final at = items.indexWhere((m) => m.key == d.key);
    if (at < 0) return;
    final was = items[at];
    items = [...items]..[at] = was.withFacts(d);
    if (d.horror && !was.horror) {
      _do(was, [
        _set({'is_horror': true})
      ]);
    } else if (!quiet) {
      notifyListeners();
      unawaited(_persist());
    }
  }

  /// Forgets the signed-in person's library in memory. What is saved on the phone stays, so
  /// changes that were still waiting are sent the next time they log in.
  void clear() {
    if (_saving != null) unawaited(saveNow());
    _later?.cancel();
    _uid = null;
    items = [];
    episodes = {};
    log = [];
    queue = [];
    _asked.clear();
    loading = offline = needsMigration = false;
    error = null;
  }

  Future<void> forgetPhoneCopy() async {
    final slot = _slot, waiting = _queueSlot;
    _saving?.cancel();
    _saving = null;
    clear();
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(slot);
    await prefs.remove(waiting);
  }

  @visibleForTesting
  Future<void> get settled => _tail;
  @visibleForTesting
  void startOver() {
    clear();
    _tail = Future.value();
  }
}

final store = CollectionStore();
