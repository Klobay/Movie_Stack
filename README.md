# MovieStack

An Android app for tracking the movies and TV shows you have seen, are watching and want to watch.
Built with Flutter. Titles come from TMDB and your library is stored in Supabase.

## Set up

1. In the Supabase SQL editor, run `supabase/migrations/001_movie_stack.sql`, then `supabase/migrations/002_tracking.sql`.
   If you already used version 1, run only the second file. It adds to your data and changes none of it.
2. Copy `env.example.json` to `env.json` and put your TMDB API key in it. Git ignores `env.json`.
3. For your own Supabase project, change the address and publishable key in `lib/env_local.dart`.

## Run

```
flutter pub get
flutter run --dart-define-from-file=env.json
```

## Build an APK

```
flutter build apk --release --target-platform android-arm64 --dart-define-from-file=env.json
```

A key built into an app can be read out of the APK. To keep it out, put the key in `supabase/tmdb_proxy.sql`,
run that file in the Supabase SQL editor, and build without `--dart-define-from-file`.
The app then asks Supabase for movie data. This also works on networks that block TMDB.

## Test

```
flutter analyze
flutter test
```

## How it fits together

| File | What it does |
| --- | --- |
| `lib/store.dart` | The library. Changes apply on the phone at once, are saved there, and are sent to Supabase in order |
| `lib/services.dart` | TMDB, the profile and the keys |
| `lib/models.dart` | Titles, episodes, sorting, filtering and places to watch |
| `lib/motion.dart` | Blur, sheets, the hold menu and transitions |
| `lib/*_screen.dart`, `lib/*_screens.dart` | The screens |

Places to watch come from JustWatch through TMDB. This product uses the TMDB API but is not endorsed or certified by TMDB.
