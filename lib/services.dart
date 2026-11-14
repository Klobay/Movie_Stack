import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';
import 'env_local.dart';
import 'models.dart';

/// Supplied with --dart-define-from-file=env.json or lib/env_local.dart (see README).
class Env {
  static const supabaseUrl = String.fromEnvironment('SUPABASE_URL', defaultValue: LocalEnv.supabaseUrl);
  static const supabaseKey = String.fromEnvironment('SUPABASE_PUBLISHABLE_KEY', defaultValue: LocalEnv.supabaseKey);
  static const tmdbKey = String.fromEnvironment('TMDB_API_KEY', defaultValue: LocalEnv.tmdbKey);
  static const redirect = 'moviestack://auth-callback';
  static bool get configured => supabaseUrl.startsWith('https://') && !supabaseUrl.contains('YOUR_') && supabaseKey.isNotEmpty && !supabaseKey.contains('YOUR_');
}

SupabaseClient get sb => Supabase.instance.client;

class _Retry implements Exception {
  const _Retry();
}

class Tmdb {
  static const _hosts = ['api.themoviedb.org', 'api.tmdb.org'];
  static int _host = 0;
  static bool _viaProxy = false;

  static Future<Map<String, dynamic>> _direct(String path, Map<String, String> q) async {
    if (Env.tmdbKey.isEmpty || Env.tmdbKey.contains('YOUR_')) throw 'TMDB key missing. Put it in lib/env_local.dart (see README).';
    final uri = Uri.https(_hosts[_host], '/3/$path', {...q, 'api_key': Env.tmdbKey, 'language': 'en-US'});
    final r = await http.get(uri).timeout(const Duration(seconds: 8));
    if (r.statusCode == 401) throw 'TMDB rejected the API key (401). Check TMDB_API_KEY.';
    if (r.statusCode == 404) throw 'Not found on TMDB.';
    if (r.statusCode != 200) throw const _Retry();
    return jsonDecode(r.body) as Map<String, dynamic>;
  }

  static bool _unreachable(Object e) => e is SocketException || e is TimeoutException || e is HandshakeException || e is http.ClientException || e is _Retry;

  static Future<Map<String, dynamic>> _get(String path, [Map<String, String> q = const {}]) async {
    if (!_viaProxy) {
      for (var attempt = 0; attempt < _hosts.length; attempt++) {
        try {
          return await _direct(path, q);
        } catch (e) {
          if (!_unreachable(e)) rethrow;
          _host = (_host + 1) % _hosts.length;
        }
      }
      _viaProxy = true;
    }
    try {
      final r = await sb.rpc('tmdb_proxy', params: {'path': path, 'params': q}).timeout(const Duration(seconds: 25));
      return Map<String, dynamic>.from(r as Map);
    } on PostgrestException catch (e) {
      if (e.code == 'PGRST202' || e.code == '42883') {
        _viaProxy = false;
        throw 'TMDB is unreachable from this network. Run supabase/tmdb_proxy.sql once in the Supabase SQL editor to route requests through Supabase.';
      }
      throw e.message;
    }
  }

  static List<Media> _parse(Map<String, dynamic> j, MediaType? forced) {
    final out = <Media>[];
    for (final e in ((j['results'] as List?) ?? const [])) {
      if (e is! Map<String, dynamic>) continue;
      final kind = forced ?? (e['media_type'] == 'tv' ? MediaType.tv : (e['media_type'] == 'movie' ? MediaType.movie : null));
      if (kind == null || e['id'] is! int || e['poster_path'] == null) continue;
      out.add(Media.fromTmdb(e, kind));
    }
    return out;
  }

  static Future<List<Media>> discover(String term, [DiscoverFilter filter = DiscoverFilter.all]) async {
    final t = term.trim();
    if (t.isEmpty) {
      return switch (filter) {
        DiscoverFilter.all => _parse(await _get('trending/all/week'), null),
        DiscoverFilter.movies => _parse(await _get('trending/movie/week'), MediaType.movie),
        DiscoverFilter.tv => _parse(await _get('trending/tv/week'), MediaType.tv),
        DiscoverFilter.horror => _parse(await _get('discover/movie', {'with_genres': '$horrorGenreId', 'sort_by': 'popularity.desc', 'include_adult': 'false'}), MediaType.movie),
      };
    }
    final q = {'query': t, 'include_adult': 'false'};
    return switch (filter) {
      DiscoverFilter.all => _parse(await _get('search/multi', q), null),
      DiscoverFilter.movies => _parse(await _get('search/movie', q), MediaType.movie),
      DiscoverFilter.tv => _parse(await _get('search/tv', q), MediaType.tv),
      DiscoverFilter.horror => _parse(await _get('search/movie', q), MediaType.movie).where((m) => m.horror).toList(),
    };
  }

  static Future<Media> detail(MediaType type, int id) async => Media.fromTmdb(await _get('${type.key}/$id', {'append_to_response': 'keywords'}), type);
}

class CollectionStore extends ChangeNotifier {
  List<Media> items = [];
  bool loading = false; String? error;

  Media? byId(MediaType type, int id) => items.where((m) => m.tmdbId == id && m.type == type).firstOrNull;

  Future<void> load() async {
    loading = true; error = null; notifyListeners();
    try {
      final rows = await sb.from('user_titles').select().order('added_at', ascending: false);
      items = rows.map<Media>((r) => Media.fromRow(r)).toList();
    } catch (e) {
      error = friendly(e);
    }
    loading = false; notifyListeners();
    backfillHorror();
  }

  final _checked = <String>{};

  Future<void> backfillHorror() async {
    for (final m in List<Media>.from(items)) {
      if (m.horror || m.type != MediaType.tv || !_checked.add('${m.type.key}-${m.tmdbId}')) continue;
      try {
        final d = await Tmdb.detail(m.type, m.tmdbId);
        if (!d.horror) continue;
        await sb.from('user_titles').update({'is_horror': true}).eq('id', m.entryId!);
        items = [for (final x in items) x.entryId == m.entryId ? x.copyWith(horror: true) : x];
        notifyListeners();
      } catch (_) {}
    }
  }

  Future<void> save(Media m) async {
    await sb.from('user_titles').upsert(m.toRow(sb.auth.currentUser!.id), onConflict: 'user_id,tmdb_id,media_type');
    await load();
  }

  Future<void> remove(Media m) async {
    await sb.from('user_titles').delete().eq('id', m.entryId!);
    await load();
  }

  void clear() => items = []; // no notify: called while building the logged-out gate
}

final store = CollectionStore();

String friendly(Object e) {
  if (e is AuthException) return e.message;
  if (e is SocketException) return 'No connection. Check your network and try again.';
  if (e is TimeoutException) return 'The server is taking too long to respond. Please try again.';
  if (e is PostgrestException) return e.message;
  return e.toString();
}

class ProfileRepo {
  static Future<Map<String, dynamic>> get() async {
    final u = sb.auth.currentUser!;
    final row = await sb.from('profiles').select().eq('id', u.id).maybeSingle();
    return {'nickname': row?['nickname'] ?? u.userMetadata?['nickname'] ?? u.userMetadata?['name'] ?? u.email!.split('@').first,
      'avatar_url': row?['avatar_url'], 'email': u.email};
  }

  static Future<void> save(String nickname, {File? photo}) async {
    final id = sb.auth.currentUser!.id;
    String? url;
    if (photo != null) {
      final path = '$id/avatar.jpg';
      await sb.storage.from('avatars').upload(path, photo, fileOptions: const FileOptions(upsert: true, contentType: 'image/jpeg'));
      url = '${sb.storage.from('avatars').getPublicUrl(path)}?v=${DateTime.now().millisecondsSinceEpoch}';
    }
    // The profile row is created by a DB trigger on sign-up, so only update it.
    await sb.from('profiles').update({'nickname': nickname, if (url != null) 'avatar_url': url}).eq('id', id);
  }

  static Future<void> deleteAccount() async {
    await sb.rpc('delete_my_account');
    try { await sb.auth.signOut(); } catch (_) {}
  }
}
