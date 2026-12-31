import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:moviestack/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Enough of Supabase to test against: three tables in memory, plus sign-in.
class FakeServer {
  final tables = <String, List<Map<String, dynamic>>>{'user_titles': [], 'episode_watches': [], 'watch_log': []};
  static const _unique = {
    'user_titles': ['user_id', 'tmdb_id', 'media_type'],
    'episode_watches': ['user_id', 'tmdb_id', 'season', 'episode'],
    'watch_log': ['id'],
  };
  final writes = <String>[];

  /// down: no network. migrated: whether 002_tracking.sql has been run. broken: titles can't be read.
  /// slow: the database gives up on every write.
  bool down = false, migrated = true, broken = false, slow = false;

  /// TMDB answers by path, given through tmdb_proxy.
  final tmdb = <String, Map<String, dynamic>>{};

  void reset() {
    for (final t in tables.values) {
      t.clear();
    }
    writes.clear();
    tmdb.clear();
    down = broken = slow = false;
    migrated = true;
  }

  static String _token() {
    String b(Map<String, dynamic> m) => base64Url.encode(utf8.encode(jsonEncode(m))).replaceAll('=', '');
    return '${b({'alg': 'HS256', 'typ': 'JWT'})}.${b({'sub': 'u1', 'exp': DateTime.now().millisecondsSinceEpoch ~/ 1000 + 3600, 'role': 'authenticated'})}.c2ln';
  }

  static bool _match(Map<String, dynamic> row, Map<String, String> q) => q.entries.every((e) {
        if (e.value.startsWith('eq.')) return '${row[e.key]}' == e.value.substring(3);
        if (e.value.startsWith('in.(')) return e.value.substring(4, e.value.length - 1).split(',').map((x) => x.replaceAll('"', '')).contains('${row[e.key]}');
        return true;
      });

  Future<http.Response> _answer(http.Request r) async {
    http.Response json(Object? body, [int code = 200]) => http.Response(jsonEncode(body), code, headers: {'content-type': 'application/json; charset=utf-8'}, request: r);
    if (down) throw http.ClientException('no network');
    final path = r.url.path, name = path.split('/').last;
    if (path.contains('/auth/v1/token')) {
      return json({
        'access_token': _token(), 'token_type': 'bearer', 'expires_in': 3600, 'refresh_token': 'r',
        'user': {'id': 'u1', 'aud': 'authenticated', 'email': 'a@b.co', 'app_metadata': <String, dynamic>{}, 'user_metadata': <String, dynamic>{}, 'created_at': '2026-01-01T00:00:00Z'},
      });
    }
    if (name == 'tmdb_proxy') {
      final asked = jsonDecode(r.body) as Map<String, dynamic>, a = tmdb['${asked['path']}'];
      return a == null ? json({'message': 'unknown path', 'code': 'P0001'}, 400) : json(a);
    }
    final rows = tables[name];
    if (rows == null) return json(name == 'profiles' ? <Object>[] : <String, Object>{});
    if (!migrated && name != 'user_titles') return json({'code': 'PGRST205', 'message': 'Could not find the table'}, 404);
    final q = r.url.queryParameters;
    if (r.method == 'GET') {
      if (broken) return json({'message': 'load failed'}, 500);
      final from = int.parse(q['offset'] ?? '0'), size = int.parse(q['limit'] ?? '1000');
      final cols = [for (final o in (q['order'] ?? '').split(',').where((o) => o.isNotEmpty)) o.split('.')];
      final out = [...rows]..sort((a, b) {
          for (final c in cols) {
            final x = a[c[0]], y = b[c[0]], d = x is num && y is num ? x.compareTo(y) : '$x'.compareTo('$y');
            if (d != 0) return c[1] == 'desc' ? -d : d;
          }
          return 0;
        });
      return json([for (final row in out.skip(from).take(size)) migrated ? {'note': null, ...row} : ({...row}..remove('note'))]);
    }
    if (slow) return json({'code': '57014', 'message': 'canceling statement due to statement timeout'}, 500);
    writes.add('${r.method} $name ${r.body}');
    if (r.method == 'POST') {
      final body = jsonDecode(r.body), keep = (r.headers['Prefer'] ?? r.headers['prefer'] ?? '').contains('ignore-duplicates');
      for (final row in (body is List ? body : [body]).cast<Map<String, dynamic>>()) {
        final i = rows.indexWhere((x) => _unique[name]!.every((k) => x[k] == row[k]));
        if (i < 0) {
          rows.add({'id': 'row${rows.length}', 'added_at': '2026-01-01T00:00:00Z', ...row});
        } else if (!keep) {
          rows[i] = {...rows[i], ...row};
        }
      }
      return http.Response('', 201, request: r);
    }
    if (r.method == 'PATCH') {
      final v = jsonDecode(r.body) as Map<String, dynamic>;
      if (!migrated && v.containsKey('note')) return json({'code': 'PGRST204', 'message': 'no note column'}, 400);
      for (final row in rows.where((x) => _match(x, q))) {
        row.addAll(v);
      }
    } else if (r.method == 'DELETE') {
      rows.removeWhere((x) => _match(x, q));
    }
    return http.Response('', 204, request: r);
  }

  Future<void> start() async {
    SharedPreferences.setMockInitialValues({});
    await Supabase.initialize(
      url: 'https://x.supabase.co',
      publishableKey: 'k',
      httpClient: MockClient(_answer),
      authOptions: const FlutterAuthClientOptions(localStorage: EmptyLocalStorage(), detectSessionInUri: false, autoRefreshToken: false),
    );
    await signIn();
  }

  Future<void> signIn() => sb.auth.signInWithPassword(email: 'a@b.co', password: 'password');

  void title(int id, {String type = 'movie', String status = 'watched', double? rating, String title = 'T'}) => tables['user_titles']!.add({
        'id': 'r$id', 'user_id': 'u1', 'tmdb_id': id, 'media_type': type, 'title': title, 'status': status, 'personal_rating': rating,
        'is_horror': false, 'genres': <String>[], 'added_at': '2026-01-${(id % 28 + 1).toString().padLeft(2, '0')}T00:00:00Z',
      });
  Map<String, dynamic> row(int id) => tables['user_titles']!.singleWhere((r) => r['tmdb_id'] == id);
}
