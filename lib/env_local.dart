// The Supabase address and publishable key. Both are made to be public: row level security protects the data.
// The TMDB key is private. Put it in env.json, which is never committed.
class LocalEnv {
  static const supabaseUrl = 'https://earnoqisxuoqmnaucgkz.supabase.co';
  static const supabaseKey = 'sb_publishable_I-joTf2_i1pfdndeSRn1_A_SJ-jyozH';
  static const tmdbKey = '';
}
