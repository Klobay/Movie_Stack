import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moviestack/auth_screens.dart';
import 'package:moviestack/home_screens.dart';
import 'package:moviestack/main.dart';
import 'package:moviestack/models.dart';
import 'package:moviestack/motion.dart';
import 'package:moviestack/profile_screen.dart';
import 'package:moviestack/services.dart';
import 'package:moviestack/store.dart';
import 'package:moviestack/title_screen.dart';
import 'package:moviestack/widgets.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'fake_server.dart';

void main() {
  final server = FakeServer();
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final inter = FontLoader('Inter');
    for (final f in ['regular', 'medium', 'semibold', 'bold', 'extrabold']) {
      inter.addFont(Future.value(File('assets/fonts/inter_$f.ttf').readAsBytesSync().buffer.asByteData()));
    }
    await inter.load();
    await server.start();
  });
  setUp(() {
    store.startOver();
    server.reset();
    server
      ..title(1, title: 'Alien', rating: 8)
      ..title(2, title: 'Dark', type: 'tv', status: 'watching')
      ..title(3, title: 'Heat', status: 'wishlist')
      ..tmdb['tv/2'] = {
        'id': 2, 'name': 'Dark', 'overview': 'Time.',
        'last_episode_to_air': {'season_number': 1, 'episode_number': 3},
        'seasons': [{'season_number': 1, 'episode_count': 3}],
        'watch/providers': {'results': {'US': {'link': 'https://www.themoviedb.org/', 'flatrate': [{'provider_name': 'Netflix'}]}}},
      }
      ..tmdb['movie/1'] = {'id': 1, 'title': 'Alien', 'runtime': 117}
      ..tmdb['movie/3'] = {'id': 3, 'title': 'Heat', 'runtime': 170}
      ..tmdb['trending/all/week'] = {
        'results': [for (var i = 10; i < 30; i++) {'id': i, 'media_type': 'movie', 'title': 'Trend $i', 'poster_path': '/p$i.jpg'}],
      };
    posterProvider = (url, px) => const AssetImage('missing');
  });

  Future<void> settle(WidgetTester t, [int n = 12]) async {
    for (var i = 0; i < n; i++) {
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 2)));
      await t.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> start(WidgetTester t, {double text = 1, Size size = const Size(393, 851)}) async {
    t.view.physicalSize = size * 2;
    t.view.devicePixelRatio = 2;
    t.platformDispatcher.textScaleFactorTestValue = text;
    addTearDown(t.view.reset);
    addTearDown(t.platformDispatcher.clearAllTestValues);
    await t.pumpWidget(const MovieStackApp());
    await settle(t, 20);
  }

  Future<void> stop(WidgetTester t) async {
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 60));
  }

  testWidgets('renewing the login keeps the open title open', (t) async {
    await start(t);
    await t.tap(find.bySemanticsLabel('Open Dark'));
    await settle(t);
    expect(find.byType(TitleScreen), findsOneWidget);
    await t.runAsync(() => sb.auth.refreshSession());
    await settle(t);
    expect(find.byType(TitleScreen), findsOneWidget);
    await stop(t);
  });

  testWidgets('a recovery link opens the new password screen', (t) async {
    await start(t);
    // ignore: invalid_use_of_internal_member
    sb.auth.notifyAllSubscribers(AuthChangeEvent.passwordRecovery);
    await settle(t);
    expect(find.byType(NewPasswordScreen), findsOneWidget);
    await t.enterText(find.byType(TextField).at(0), 'longenough');
    await t.enterText(find.byType(TextField).at(1), 'different1');
    await t.tap(find.text('Save password'));
    await settle(t, 3);
    expect(find.text('The two passwords don’t match'), findsOneWidget);
    await settle(t, 50);
    await t.ensureVisible(find.text('Keep my old one'));
    await t.tap(find.text('Keep my old one'));
    await settle(t);
    expect(find.byType(Shell), findsOneWidget);
    // The last event is replayed to the next listener, so leave an ordinary one behind.
    await t.runAsync(server.signIn);
    await stop(t);
  });

  testWidgets('seeing an episode from the library moves the show on', (t) async {
    await start(t);
    expect(find.text('Next: S1 E1'), findsOneWidget);
    await t.tap(find.bySemanticsLabel('Mark S1 E1 as seen'));
    await settle(t);
    expect(find.text('Next: S1 E2'), findsOneWidget);
    expect(find.text('S1 E1 marked as seen'), findsOneWidget);
    expect(server.tables['episode_watches'], hasLength(1));
    await t.tap(find.text('Undo'));
    await settle(t);
    expect(find.text('Next: S1 E1'), findsOneWidget);
    expect(server.tables['episode_watches'], isEmpty);
    await stop(t);
  });

  testWidgets('holding a poster marks it watched without opening it', (t) async {
    await start(t);
    await t.scrollUntilVisible(find.bySemanticsLabel('Heat, Wishlist'), 120, scrollable: find.byType(Scrollable).first);
    await t.drag(find.byType(CustomScrollView).first, const Offset(0, -150));
    await settle(t, 3);
    await t.longPress(find.bySemanticsLabel('Heat, Wishlist').first);
    await settle(t, 6);
    await t.tap(find.text('Mark as watched'));
    await settle(t);
    expect(find.byType(TitleScreen), findsNothing);
    expect(server.row(3)['status'], 'watched');
    expect(server.tables['watch_log'], hasLength(1));
    await t.tap(find.text('Undo'));
    await settle(t);
    expect(server.row(3)['status'], 'wishlist');
    await stop(t);
  });

  testWidgets('rating from the title page, and dragging the sheet away', (t) async {
    await start(t);
    await t.tap(find.bySemanticsLabel('Open Dark'));
    await settle(t);
    await t.tap(find.text('Rate'));
    await settle(t, 6);
    expect(find.byType(RateSheet), findsOneWidget);
    await t.timedDrag(find.text('How was it?'), const Offset(0, 300), const Duration(milliseconds: 400));
    await settle(t, 6);
    expect(find.byType(RateSheet), findsNothing);
    await t.tap(find.text('Rate'));
    await settle(t, 6);
    await t.tap(find.text('Save rating'));
    await settle(t);
    expect(server.row(2)['personal_rating'], 7);
    expect(server.row(2)['status'], 'watching', reason: 'rating a show partway through does not finish it');
    await stop(t);
  });

  testWidgets('rating something unwatched marks it watched, from the menu', (t) async {
    await start(t);
    await t.scrollUntilVisible(find.bySemanticsLabel('Heat, Wishlist'), 120, scrollable: find.byType(Scrollable).first);
    await t.drag(find.byType(CustomScrollView).first, const Offset(0, -150));
    await settle(t, 3);
    await t.longPress(find.bySemanticsLabel('Heat, Wishlist').first);
    await settle(t, 6);
    await t.tap(find.text('Rate'));
    await settle(t, 8);
    await t.tap(find.text('Save rating'));
    await settle(t);
    expect(server.row(3)['status'], 'watched');
    expect(server.row(3)['personal_rating'], 7);
    await stop(t);
  });

  testWidgets('library filters combine on the page, count, and clear', (t) async {
    await start(t);
    int cards() => find.byType(PosterCard).evaluate().length;
    final all = store.items.length, movies = store.items.where((m) => !m.isTv).length;
    expect(cards(), all);
    await t.tap(find.text('Movies  $movies'));
    await settle(t, 4);
    expect(cards(), movies);
    final wished = store.items.where((m) => !m.isTv && m.status == WatchStatus.wishlist).length;
    await t.tap(find.bySemanticsLabel('Wishlist, $wished'));
    await settle(t, 4);
    expect(cards(), wished);
    await t.tap(find.bySemanticsLabel('Wishlist, $wished'));
    await settle(t, 4);
    expect(cards(), movies);
    await t.tap(find.text('Newest added'));
    await settle(t);
    await t.tap(find.text('A to Z'));
    await settle(t);
    expect(find.text('A to Z'), findsOneWidget);
    await t.tap(find.bySemanticsLabel('Clear filters'));
    await settle(t, 4);
    expect(cards(), all);
    expect(find.bySemanticsLabel('Clear filters'), findsNothing);
    await stop(t);
  });

  testWidgets('one tap marks an episode, another takes it back', (t) async {
    await start(t);
    await t.tap(find.bySemanticsLabel('Open Dark'));
    await settle(t);
    await t.ensureVisible(find.bySemanticsLabel('Episode 2, not seen'));
    await settle(t, 2);
    await t.tap(find.bySemanticsLabel('Episode 2, not seen'));
    await settle(t);
    expect(find.text('1 of 3 seen'), findsOneWidget);
    await t.tap(find.bySemanticsLabel('Episode 2, seen'));
    await settle(t);
    expect(find.text('0 of 3 seen'), findsOneWidget);
    await t.tap(find.text('Mark all of season 1 as seen'));
    await settle(t);
    expect(find.text('All seen'), findsOneWidget);
    expect(server.row(2)['status'], 'watched');
    await stop(t);
  });

  testWidgets('the keyboard stays closed when coming back from a title', (t) async {
    server.tmdb['search/multi'] = server.tmdb['trending/all/week']!;
    await start(t);
    await t.tap(find.bySemanticsLabel('Discover'));
    await settle(t);
    await t.tap(find.byType(SearchBox));
    await t.enterText(find.byType(TextField), 'trend');
    await settle(t);
    expect(t.testTextInput.isVisible, isTrue);
    await t.tap(find.bySemanticsLabel('Trend 10'));
    await settle(t);
    expect(t.testTextInput.isVisible, isFalse);
    await t.tap(find.bySemanticsLabel('Back'));
    await settle(t);
    expect(find.byType(TitleScreen), findsNothing);
    expect(t.testTextInput.isVisible, isFalse);
    await stop(t);
  });

  testWidgets('the title page lists legal places to watch', (t) async {
    await start(t);
    await t.tap(find.bySemanticsLabel('Open Dark'));
    await settle(t);
    await t.tap(find.text('Where to watch'));
    await settle(t, 8);
    expect(find.text('Netflix'), findsOneWidget);
    expect(find.text('Availability by JustWatch'), findsOneWidget);
    await stop(t);
  });

  for (final (text, size) in [(1.0, const Size(393, 851)), (1.3, const Size(393, 851)), (2.0, const Size(360, 640)), (1.0, const Size(851, 393))]) {
    testWidgets('nothing is cut off at ${text}x text on ${size.width.toInt()}x${size.height.toInt()}', (t) async {
      await start(t, text: text, size: size);
      final shown = <String>[];
      final before = FlutterError.onError;
      FlutterError.onError = (d) => shown.add('${d.exceptionAsString().split('\n').first} ${RegExp(r'lib/\S+').firstMatch(d.toString())?[0]}');
      try {
      Future<void> scroll() async {
        for (var i = 0; i < 5; i++) {
          await t.dragFrom(Offset(size.width / 2, size.height * 0.6), Offset(0, -size.height * 0.4));
          await settle(t, 2);
        }
      }

      await scroll();
      final nav = t.state(find.byType(Shell));
      goToTab(nav.context, 0);
      for (final tab in ['Discover', 'Profile']) {
        await t.tap(find.descendant(of: find.byType(GlassNav), matching: find.bySemanticsLabel(tab)));
        await settle(t, 6);
        await scroll();
      }
      final n = Navigator.of(nav.context);
      for (final page in <Widget>[
        TitleScreen(store.items.firstWhere((m) => m.isTv), heroTag: 'x'),
        const AuthScreen(),
        const AuthScreen(signUp: true),
        const WelcomeScreen(),
        NewPasswordScreen(onDone: () {}),
        const EditProfileScreen({'nickname': 'Aa', 'email': 'someone@example.com'}),
      ]) {
        n.push(titleRoute<void>(page));
        await settle(t, 8);
        await scroll();
        n.pop();
        await settle(t, 6);
      }
      for (final sheet in <Widget>[RateSheet(store.items.first), NoteSheet(store.items.first)]) {
        n.push(SheetRoute<void>((_) => sheet));
        await settle(t, 6);
        n.pop();
        await settle(t, 6);
      }
      } finally {
        FlutterError.onError = before;
      }
      expect(shown.toSet(), isEmpty);
      await stop(t);
    });
  }
}

