enum WatchStatus {
  watched('Watched', 'watched'),
  watching('Watching', 'watching'),
  wishlist('Wishlist', 'wishlist');

  final String label, key;
  const WatchStatus(this.label, this.key);
  static WatchStatus? parse(String? k) => values.where((s) => s.key == k).firstOrNull;
}

enum MediaType {
  movie('Movie', 'movie'),
  tv('TV Show', 'tv');

  final String label, key;
  const MediaType(this.label, this.key);
  static MediaType parse(String? k) => k == 'tv' ? MediaType.tv : MediaType.movie;
}

enum DiscoverFilter {
  all('All'),
  movies('Movies'),
  tv('TV shows'),
  horror('Horror');

  final String label;
  const DiscoverFilter(this.label);
}

const _genreNames = {
  28: 'Action', 12: 'Adventure', 16: 'Animation', 35: 'Comedy', 80: 'Crime', 99: 'Documentary', 18: 'Drama', 10751: 'Family',
  14: 'Fantasy', 36: 'History', 27: 'Horror', 10402: 'Music', 9648: 'Mystery', 10749: 'Romance', 878: 'Sci-Fi', 10770: 'TV Movie',
  53: 'Thriller', 10752: 'War', 37: 'Western', 10759: 'Action & Adventure', 10762: 'Kids', 10763: 'News', 10764: 'Reality',
  10765: 'Sci-Fi & Fantasy', 10766: 'Soap', 10767: 'Talk', 10768: 'War & Politics',
};

const horrorGenreId = 27;

/// A season number and an episode number.
typedef Episode = (int season, int episode);

class Media {
  final int tmdbId;
  final MediaType type;
  final String title;
  final String? posterUrl, overview, releaseDate, addedAt, note;
  final List<String> genres;
  final WatchStatus? status;
  final bool horror;
  final double? rating;

  /// Minutes. Null means not looked up yet, 0 means TMDB does not know.
  final int? runtime;

  /// Season number to the number of episodes that have aired. Null means not looked up yet.
  final Map<int, int>? seasons;

  const Media({
    required this.tmdbId,
    this.type = MediaType.movie,
    required this.title,
    this.posterUrl,
    this.overview,
    this.releaseDate,
    this.addedAt,
    this.note,
    this.genres = const [],
    this.status,
    this.horror = false,
    this.rating,
    this.runtime,
    this.seasons,
  });

  String get key => '${type.key}-$tmdbId';
  String get year => (releaseDate != null && releaseDate!.length >= 4) ? releaseDate!.substring(0, 4) : '—';
  bool get saved => status != null;
  bool get isTv => type == MediaType.tv;

  String get length {
    if (isTv) {
      final n = seasons?.length ?? 0;
      return n == 0 ? '' : (n == 1 ? '1 season' : '$n seasons');
    }
    final m = runtime ?? 0;
    return m == 0 ? '' : (m < 60 ? '${m}m' : '${m ~/ 60}h ${m % 60}m');
  }

  static String? posterFrom(dynamic path) => path is String && path.isNotEmpty ? 'https://image.tmdb.org/t/p/w500$path' : null;

  static Map<int, int> _airedSeasons(Map<String, dynamic> j) {
    final last = j['last_episode_to_air'];
    if (last is! Map) return const {};
    final lastSeason = (last['season_number'] as num?)?.toInt() ?? 0, lastEpisode = (last['episode_number'] as num?)?.toInt() ?? 0;
    final out = <int, int>{};
    for (final s in ((j['seasons'] as List?) ?? const []).whereType<Map>()) {
      final n = (s['season_number'] as num?)?.toInt() ?? 0, count = (s['episode_count'] as num?)?.toInt() ?? 0;
      if (n < 1 || n > lastSeason) continue;
      final aired = n == lastSeason && lastEpisode < count ? lastEpisode : count;
      if (aired > 0) out[n] = aired;
    }
    return out;
  }

  factory Media.fromTmdb(Map<String, dynamic> j, MediaType type) {
    final ids = ((j['genre_ids'] as List?) ?? const []).whereType<int>().toList();
    final detailed = ((j['genres'] as List?) ?? const []).whereType<Map>().toList();
    final names = detailed.isNotEmpty ? detailed.map((g) => '${g['name']}').toList() : ids.map((i) => _genreNames[i]).whereType<String>().toList();
    final kw = j['keywords'];
    final keywords = kw is Map ? ((kw['keywords'] ?? kw['results']) as List? ?? const []) : const [];
    final keywordHorror = keywords.any((k) => k is Map && '${k['name']}'.toLowerCase().contains('horror'));
    final overview = '${j['overview'] ?? ''}'.trim();
    final date = '${j[type == MediaType.tv ? 'first_air_date' : 'release_date'] ?? ''}';
    return Media(
      tmdbId: j['id'] as int,
      type: type,
      title: '${j[type == MediaType.tv ? 'name' : 'title'] ?? 'Untitled'}',
      posterUrl: posterFrom(j['poster_path']),
      overview: overview.isEmpty ? null : overview,
      releaseDate: date.isEmpty ? null : date,
      genres: names,
      horror: ids.contains(horrorGenreId) || detailed.any((g) => g['id'] == horrorGenreId) || keywordHorror,
      runtime: j.containsKey('runtime') ? (j['runtime'] as num?)?.toInt() ?? 0 : null,
      seasons: j.containsKey('seasons') ? _airedSeasons(j) : null,
    );
  }

  factory Media.fromRow(Map<String, dynamic> r) => Media(
        tmdbId: (r['tmdb_id'] as num).toInt(),
        type: MediaType.parse(r['media_type'] as String?),
        title: r['title'] as String,
        posterUrl: r['poster_url'] as String?,
        overview: r['overview'] as String?,
        releaseDate: r['release_date'] as String?,
        addedAt: r['added_at'] as String?,
        note: r['note'] as String?,
        genres: ((r['genres'] as List?) ?? []).cast<String>(),
        status: WatchStatus.parse(r['status'] as String?),
        horror: r['is_horror'] == true,
        rating: (r['personal_rating'] as num?)?.toDouble(),
        runtime: (r['runtime'] as num?)?.toInt(),
        seasons: (r['seasons'] as Map?)?.map((k, v) => MapEntry(int.parse('$k'), (v as num).toInt())),
      );

  /// The columns of public.user_titles.
  Map<String, dynamic> toRow(String uid) => {
        'user_id': uid,
        'tmdb_id': tmdbId,
        'media_type': type.key,
        'title': title,
        'poster_url': posterUrl,
        'overview': (overview ?? '').length > 12000 ? overview!.substring(0, 12000) : overview,
        'release_date': (releaseDate ?? '').isEmpty ? null : releaseDate,
        'genres': genres,
        'status': (status ?? WatchStatus.wishlist).key,
        'is_horror': horror,
        'personal_rating': rating,
        if (addedAt != null) 'added_at': addedAt,
      };

  /// Everything, for the copy kept on the phone.
  Map<String, dynamic> toCache(String uid) => {
        ...toRow(uid),
        'note': note,
        'runtime': runtime,
        'seasons': seasons?.map((k, v) => MapEntry('$k', v)),
      };

  Media copyWith({
    WatchStatus? status,
    bool? horror,
    double? rating,
    bool clearRating = false,
    String? overview,
    String? note,
    bool clearNote = false,
    String? addedAt,
    int? runtime,
    Map<int, int>? seasons,
  }) =>
      Media(
        tmdbId: tmdbId,
        type: type,
        title: title,
        posterUrl: posterUrl,
        overview: overview ?? this.overview,
        releaseDate: releaseDate,
        addedAt: addedAt ?? this.addedAt,
        note: clearNote ? null : (note ?? this.note),
        genres: genres,
        status: status ?? this.status,
        horror: horror ?? this.horror,
        rating: clearRating ? null : (rating ?? this.rating),
        runtime: runtime ?? this.runtime,
        seasons: seasons ?? this.seasons,
      );

  /// Takes the facts TMDB knows from [d] and keeps everything personal.
  Media withFacts(Media d) => copyWith(
        horror: d.horror || horror,
        overview: (overview ?? '').isEmpty ? d.overview : null,
        runtime: d.runtime,
        seasons: d.seasons,
      );
}

/// One time a title was watched.
class WatchEntry {
  final String id;
  final String mediaKey;

  /// yyyy-mm-dd
  final String day;
  const WatchEntry(this.id, this.mediaKey, this.day);
}

String dayKey(DateTime d) => '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

String niceDay(String day, {DateTime? now}) {
  final d = DateTime.parse(day), n = now ?? DateTime.now();
  if (dayKey(n) == day) return 'Today';
  if (dayKey(DateTime(n.year, n.month, n.day - 1)) == day) return 'Yesterday';
  return '${d.day} ${_months[d.month - 1]} ${d.year}';
}

/// Every aired episode, in order.
List<Episode> airedEpisodes(Media m) {
  final seasons = m.seasons ?? const {};
  return [
    for (final s in seasons.keys.toList()..sort())
      for (var e = 1; e <= seasons[s]!; e++) (s, e)
  ];
}

/// The first aired episode after the furthest one seen, or null when caught up.
Episode? nextEpisode(Media m, Set<Episode> seen) {
  final all = airedEpisodes(m);
  final last = all.lastIndexWhere(seen.contains);
  return last + 1 < all.length ? all[last + 1] : null;
}

enum SortBy {
  newest('Newest added'),
  watched('Last watched'),
  rating('My rating'),
  year('Release year'),
  title('A to Z'),
  longest('Longest'),
  shortest('Shortest');

  final String label;
  const SortBy(this.label);
}

class LibraryQuery {
  final String text;
  final WatchStatus? status;
  final MediaType? type;
  final String? genre;
  final bool horror;
  final SortBy sort;
  const LibraryQuery({this.text = '', this.status, this.type, this.genre, this.horror = false, this.sort = SortBy.newest});

  /// True when this shows anything other than the whole library, newest first.
  bool get active => text.trim().isNotEmpty || status != null || type != null || genre != null || horror || sort != SortBy.newest;

  LibraryQuery copyWith({String? text, WatchStatus? Function()? status, MediaType? Function()? type, String? Function()? genre, bool? horror, SortBy? sort}) => LibraryQuery(
        text: text ?? this.text,
        status: status == null ? this.status : status(),
        type: type == null ? this.type : type(),
        genre: genre == null ? this.genre : genre(),
        horror: horror ?? this.horror,
        sort: sort ?? this.sort,
      );

  bool matches(Media m) {
    final q = text.trim().toLowerCase();
    return (type == null || m.type == type) &&
        (genre == null || m.genres.contains(genre)) &&
        (!horror || m.horror) &&
        (q.isEmpty || m.title.toLowerCase().contains(q) || m.genres.any((g) => g.toLowerCase().contains(q)));
  }

  /// [watched] is the order for [SortBy.watched], latest first.
  List<Media> apply(List<Media> all, {List<Media> watched = const []}) {
    final turn = {if (sort == SortBy.watched) for (final (i, m) in watched.indexed) m.key: i};
    final out = [
      for (final m in all)
        if ((status == null || m.status == status) && matches(m)) m
    ];
    // Titles without the value being sorted on always go last.
    int by(num? a, num? b, bool descending) {
      final x = (a ?? 0) == 0, y = (b ?? 0) == 0;
      if (x || y) return x == y ? 0 : (x ? 1 : -1);
      return descending ? b!.compareTo(a!) : a!.compareTo(b!);
    }

    int byAdded(Media a, Media b) => (b.addedAt ?? '').compareTo(a.addedAt ?? '');
    int byChoice(Media a, Media b) => switch (sort) {
          SortBy.newest => 0,
          SortBy.watched => (turn[a.key] ?? turn.length).compareTo(turn[b.key] ?? turn.length),
          SortBy.rating => (b.rating ?? -1).compareTo(a.rating ?? -1),
          SortBy.year => (b.releaseDate ?? '').compareTo(a.releaseDate ?? ''),
          SortBy.title => a.title.toLowerCase().compareTo(b.title.toLowerCase()),
          SortBy.longest => by(a.runtime, b.runtime, true),
          SortBy.shortest => by(a.runtime, b.runtime, false),
        };
    return out..sort((a, b) {
        final c = byChoice(a, b);
        return c != 0 ? c : byAdded(a, b);
      });
  }
}

/// A legal place to watch a title in one country.
class WatchOption {
  final String name, kind, url;
  final String? logoUrl;
  const WatchOption(this.name, this.kind, this.url, this.logoUrl);
}

const _kinds = [('free', 'Free'), ('ads', 'Free with ads'), ('flatrate', 'Subscription'), ('rent', 'Rent'), ('buy', 'Buy')];

/// TMDB gives one page per title and country, not a link per service, so services with a
/// known search page open there and the rest open the TMDB page.
String _serviceUrl(String name, String title, String fallback) {
  final n = name.toLowerCase(), q = Uri.encodeComponent(title);
  if (n.contains('amazon') || n.contains('prime video')) return 'https://www.primevideo.com/search?phrase=$q';
  if (n.contains('netflix')) return 'https://www.netflix.com/search?q=$q';
  if (n.contains('youtube')) return 'https://www.youtube.com/results?search_query=$q';
  if (n.contains('google play')) return 'https://play.google.com/store/search?q=$q&c=movies';
  if (n.contains('apple tv')) return 'https://tv.apple.com/search?term=$q';
  if (n.contains('tubi')) return 'https://tubitv.com/search/$q';
  if (n.contains('plex')) return 'https://watch.plex.tv/search?q=$q';
  return fallback;
}

/// Country code to at most five places to watch, free ones first.
Map<String, List<WatchOption>> parseWatchOptions(dynamic json, String title, {int limit = 5}) {
  final results = json is Map ? json['results'] : null;
  if (results is! Map) return const {};
  final out = <String, List<WatchOption>>{};
  results.forEach((country, v) {
    if (v is! Map) return;
    final link = '${v['link'] ?? 'https://www.themoviedb.org/'}';
    final names = <String>{}, list = <WatchOption>[];
    for (final (key, label) in _kinds) {
      for (final p in ((v[key] as List?) ?? const []).whereType<Map>()) {
        final name = '${p['provider_name'] ?? ''}';
        if (name.isEmpty || list.length >= limit || !names.add(name)) continue;
        final logo = p['logo_path'];
        list.add(WatchOption(name, label, _serviceUrl(name, title, link), logo is String ? 'https://image.tmdb.org/t/p/w92$logo' : null));
      }
    }
    if (list.isNotEmpty) out['$country'] = list;
  });
  return out;
}

String? validateEmail(String? v) => RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch((v ?? '').trim()) ? null : 'Enter a valid email';
String? validatePassword(String? v) => (v ?? '').length >= 8 ? null : 'At least 8 characters';
String? validateNickname(String? v) {
  final t = (v ?? '').trim();
  return t.length >= 2 && t.length <= 24 ? null : '2–24 characters';
}
