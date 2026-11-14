-- OPTIONAL. Only run this if Discover says "TMDB is unreachable from this network".
-- It lets the app fetch TMDB through Supabase's servers. This file holds your TMDB key: gitignored, do not commit it.
create extension if not exists http with schema extensions;

create or replace function public.tmdb_proxy(path text, params jsonb default '{}'::jsonb)
returns jsonb
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  resp extensions.http_response;
  qs text;
  tmdb_key constant text := '1f842ec26f06e60362f1195b7362958a';
begin
  if auth.uid() is null then
    raise exception 'Not authenticated';
  end if;
  if path !~ '^(search/(multi|movie|tv)|trending/(all|movie|tv)/week|discover/movie|(movie|tv)/[0-9]+)$' then
    raise exception 'Unsupported path';
  end if;
  select string_agg(extensions.urlencode(k) || '=' || extensions.urlencode(v), '&')
    into qs
    from jsonb_each_text(coalesce(params, '{}'::jsonb)) as t(k, v);
  perform extensions.http_set_curlopt('CURLOPT_TIMEOUT', '7');
  resp := extensions.http_get('https://api.themoviedb.org/3/' || path || '?api_key=' || tmdb_key || '&language=en-US' || coalesce('&' || qs, ''));
  if resp.status <> 200 then
    raise exception 'TMDB error (%)', resp.status;
  end if;
  return resp.content::jsonb;
end;
$$;

revoke all on function public.tmdb_proxy(text, jsonb) from public, anon;
grant execute on function public.tmdb_proxy(text, jsonb) to authenticated;
