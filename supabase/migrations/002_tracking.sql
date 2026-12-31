-- MOVIE STACK 2.0: episodes seen, watch dates and notes.
-- Paste the whole file into Supabase Dashboard > SQL Editor, then Run. Safe to run more than once.
-- It only adds things. No existing title, rating or profile is changed.
-- Until it is run, the app keeps this data on the phone and sends it up afterwards.

alter table public.user_titles add column if not exists note text check (note is null or char_length(note) <= 2000);

create table if not exists public.episode_watches (
  user_id uuid not null references auth.users(id) on delete cascade,
  tmdb_id bigint not null,
  season integer not null check (season > 0),
  episode integer not null check (episode > 0),
  seen_at timestamptz not null default now(),
  primary key (user_id, tmdb_id, season, episode)
);

create table if not exists public.watch_log (
  id uuid primary key,
  user_id uuid not null references auth.users(id) on delete cascade,
  tmdb_id bigint not null,
  media_type text not null check (media_type in ('movie', 'tv')),
  watched_on date not null,
  created_at timestamptz not null default now()
);
create index if not exists watch_log_user on public.watch_log (user_id, watched_on desc);

alter table public.episode_watches enable row level security;
alter table public.watch_log enable row level security;

drop policy if exists "Users manage own episodes" on public.episode_watches;
create policy "Users manage own episodes" on public.episode_watches for all to authenticated
using ((select auth.uid()) = user_id) with check ((select auth.uid()) = user_id);

drop policy if exists "Users manage own watch log" on public.watch_log;
create policy "Users manage own watch log" on public.watch_log for all to authenticated
using ((select auth.uid()) = user_id) with check ((select auth.uid()) = user_id);

grant select, insert, update, delete on public.episode_watches, public.watch_log to authenticated;

-- updated_at was never kept up to date.
create or replace function public.touch_updated_at()
returns trigger language plpgsql set search_path = ''
as $$
begin
  new.updated_at := now();
  return new;
end;
$$;
drop trigger if exists touch_user_titles on public.user_titles;
create trigger touch_user_titles before update on public.user_titles
  for each row execute function public.touch_updated_at();

notify pgrst, 'reload schema';
