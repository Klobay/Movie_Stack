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
  tv('TV Shows'),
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

class Media {
  final int tmdbId;
  final MediaType type;
  final String title;
  final String? posterUrl, overview, releaseDate;
  final List<String> genres;
  final WatchStatus? status;
  final bool horror;
  final double? rating;
  final String? entryId;

  const Media({
    required this.tmdbId,
    this.type = MediaType.movie,
    required this.title,
    this.posterUrl,
    this.overview,
    this.releaseDate,
    this.genres = const [],
    this.status,
    this.horror = false,
    this.rating,
    this.entryId,
  });

  String get year => (releaseDate != null && releaseDate!.length >= 4) ? releaseDate!.substring(0, 4) : '—';
  bool get saved => entryId != null;

  static String? posterFrom(dynamic path) => path is String && path.isNotEmpty ? 'https://image.tmdb.org/t/p/w500$path' : null;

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
    );
  }

  factory Media.fromRow(Map<String, dynamic> r) => Media(
        tmdbId: (r['tmdb_id'] as num).toInt(),
        type: MediaType.parse(r['media_type'] as String?),
        title: r['title'] as String,
        posterUrl: r['poster_url'] as String?,
        overview: r['overview'] as String?,
        releaseDate: r['release_date'] as String?,
        genres: ((r['genres'] as List?) ?? []).cast<String>(),
        status: WatchStatus.parse(r['status'] as String?),
        horror: r['is_horror'] == true,
        rating: (r['personal_rating'] as num?)?.toDouble(),
        entryId: r['id'] as String?,
      );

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
      };

  Media copyWith({WatchStatus? status, bool? horror, double? rating, bool clearRating = false, String? overview}) => Media(
        tmdbId: tmdbId,
        type: type,
        title: title,
        posterUrl: posterUrl,
        overview: overview ?? this.overview,
        releaseDate: releaseDate,
        genres: genres,
        status: status ?? this.status,
        horror: horror ?? this.horror,
        rating: clearRating ? null : (rating ?? this.rating),
        entryId: entryId,
      );
}

List<Media> filterMedia(List<Media> all, WatchStatus? status, bool horrorOnly) =>
    all.where((m) => (status == null || m.status == status) && (!horrorOnly || m.horror)).toList();

int countStatus(List<Media> all, WatchStatus? s) => filterMedia(all, s, false).length;

String? validateEmail(String? v) => RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch((v ?? '').trim()) ? null : 'Enter a valid email';
String? validatePassword(String? v) => (v ?? '').length >= 8 ? null : 'At least 8 characters';
String? validateNickname(String? v) {
  final t = (v ?? '').trim();
  return t.length >= 2 && t.length <= 24 ? null : '2–24 characters';
}
