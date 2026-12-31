import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moviestack/auth_screens.dart';
import 'package:moviestack/brand.dart';
import 'package:moviestack/theme.dart';
import 'package:moviestack/widgets.dart';

Widget host(Widget child) => MaterialApp(theme: buildTheme(), home: child);

void main() {
  testWidgets('welcome screen leads to sign up and log in', (tester) async {
    await tester.pumpWidget(host(const WelcomeScreen()));
    await tester.pump(const Duration(milliseconds: 700));
    expect(find.text('Everything you watch, in one place'), findsOneWidget);
    await tester.ensureVisible(find.text('Get started'));
    await tester.tap(find.text('Get started'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Create your account'), findsOneWidget);
    expect(find.text('Nickname'), findsOneWidget);
    await tester.tap(find.text('Log in'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Welcome back'), findsOneWidget);
    expect(find.text('Nickname'), findsNothing);
    expect(find.text('Continue with Google'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('what is wrong shows under the field, without calling the server', (tester) async {
    await tester.pumpWidget(host(const AuthScreen()));
    await tester.pump(const Duration(milliseconds: 700));
    await tester.tap(find.text('Log in').last);
    await tester.pump();
    expect(find.text('Enter a valid email'), findsOneWidget);
    expect(find.text('Enter your password'), findsOneWidget);
  });

  testWidgets('the back button leaves the reset step before it leaves the page', (tester) async {
    await tester.pumpWidget(host(const AuthScreen()));
    await tester.pump(const Duration(milliseconds: 700));
    await tester.tap(find.text('Forgot your password?'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Reset your password'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('Back'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Welcome back'), findsOneWidget);
  });

  testWidgets('the opening animation covers the app until it is ready, then goes away', (tester) async {
    final ready = Completer<void>();
    await tester.pumpWidget(host(Opening(ready: ready.future, builder: (_) => const Scaffold(body: Text('app')))));
    await tester.pump(const Duration(seconds: 2));
    expect(find.text('app'), findsNothing);
    ready.complete();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('app'), findsOneWidget);
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.byWidgetPredicate((w) => w is CustomPaint && w.painter is OpeningPainter), findsNothing);
  });

  testWidgets('chip pill reports taps', (tester) async {
    var taps = 0;
    await tester.pumpWidget(host(Scaffold(body: ChipPill('Movies', false, () => taps++))));
    await tester.tap(find.text('Movies'));
    expect(taps, 1);
  });
}
