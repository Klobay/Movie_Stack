import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moviestack/auth_screens.dart';
import 'package:moviestack/models.dart';
import 'package:moviestack/theme.dart';
import 'package:moviestack/widgets.dart';

Widget host(Widget child) => MaterialApp(theme: buildTheme(), home: child);

void main() {
  testWidgets('welcome screen shows the headline and both actions', (tester) async {
    await tester.pumpWidget(host(const WelcomeScreen()));
    await tester.pump(const Duration(milliseconds: 700));
    expect(find.text('Your movies and shows, all in one place.'), findsOneWidget);
    expect(find.text('Get started'), findsOneWidget);
    expect(find.text('I already have an account'), findsOneWidget);
  });

  testWidgets('login screen shows its fields and Google button', (tester) async {
    await tester.pumpWidget(host(const LoginScreen()));
    await tester.pump(const Duration(milliseconds: 700));
    expect(find.text('Welcome back,'), findsOneWidget);
    expect(find.text('Email'), findsOneWidget);
    expect(find.text('Password'), findsOneWidget);
    expect(find.text('Continue with Google'), findsOneWidget);
  });

  testWidgets('empty email shows a validation message instead of calling the server', (tester) async {
    await tester.pumpWidget(host(const LoginScreen()));
    await tester.pump(const Duration(milliseconds: 700));
    await tester.tap(find.text('Log in'));
    await tester.pump();
    expect(find.text('Enter a valid email'), findsOneWidget);
  });

  testWidgets('status tags use the movie wording', (tester) async {
    await tester.pumpWidget(host(const Scaffold(body: Column(children: [StatusTag(WatchStatus.watched), StatusTag(WatchStatus.watching), StatusTag(WatchStatus.wishlist)]))));
    expect(find.text('Watched'), findsOneWidget);
    expect(find.text('Watching'), findsOneWidget);
    expect(find.text('Wishlist'), findsOneWidget);
  });

  testWidgets('chip pill reports taps', (tester) async {
    var taps = 0;
    await tester.pumpWidget(host(Scaffold(body: ChipPill('Movies', false, () => taps++))));
    await tester.tap(find.text('Movies'));
    expect(taps, 1);
  });
}
