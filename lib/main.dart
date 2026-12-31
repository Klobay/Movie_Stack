import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'auth_screens.dart';
import 'home_screens.dart';
import 'services.dart';
import 'store.dart';
import 'theme.dart';
import 'widgets.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  SystemChrome.setSystemUIOverlayStyle(overlayStyle);
  if (!Env.configured) {
    runApp(const SetupNeededApp());
    return;
  }
  await Supabase.initialize(
    url: Env.supabaseUrl,
    publishableKey: Env.supabaseKey,
    authOptions: const FlutterAuthClientOptions(authFlowType: AuthFlowType.pkce),
  );
  runApp(const MovieStackApp());
}

final messenger = GlobalKey<ScaffoldMessengerState>();

class MovieStackApp extends StatelessWidget {
  const MovieStackApp({super.key});
  @override
  Widget build(BuildContext c) => MaterialApp(
        title: 'MovieStack',
        debugShowCheckedModeBanner: false,
        scaffoldMessengerKey: messenger,
        theme: buildTheme(),
        scrollBehavior: const _NoGlow(),
        home: const AuthGate(),
      );
}

class _NoGlow extends MaterialScrollBehavior {
  const _NoGlow();
  @override
  Widget buildOverscrollIndicator(BuildContext c, Widget child, ScrollableDetails d) => child;
}

/// Shows the app to someone logged in and the welcome screen to anyone else.
class AuthGate extends StatefulWidget {
  const AuthGate({super.key});
  @override
  State<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<AuthGate> {
  String? uid = sb.auth.currentUser?.id;
  bool newPassword = false;
  late final StreamSubscription<AuthState> sub;

  @override
  void initState() {
    super.initState();
    sub = sb.auth.onAuthStateChange.listen(_changed, onError: (Object e) {
      if (e is AuthRetryableFetchException) return; // Only offline.
      messenger.currentState?.showSnackBar(SnackBar(content: Text(friendly(e), style: ts(14, color: C.danger))));
    });
  }

  @override
  void dispose() {
    sub.cancel();
    super.dispose();
  }

  void _changed(AuthState s) {
    final id = s.session?.user.id, recovery = s.event == AuthChangeEvent.passwordRecovery;
    // The login is renewed about every hour. That must not close what is open.
    if (id == uid && !recovery) return;
    if (id != uid) store.clear();
    Navigator.of(context).popUntil((r) => r.isFirst);
    setState(() {
      uid = id;
      newPassword = id != null && (recovery || newPassword);
    });
  }

  @override
  Widget build(BuildContext c) => AnimatedSwitcher(
        duration: const Duration(milliseconds: 420),
        child: uid == null
            ? const WelcomeScreen()
            : newPassword
                ? NewPasswordScreen(onDone: () => setState(() => newPassword = false))
                : Shell(key: ValueKey(uid)),
      );
}

class SetupNeededApp extends StatelessWidget {
  const SetupNeededApp({super.key});
  @override
  Widget build(BuildContext c) => MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: buildTheme(),
        home: Ambient(
          child: Scaffold(
            body: SafeArea(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(28, 0, 28, 28),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const BrandBar(),
                  const SizedBox(height: 40),
                  Text('One more step', style: ts(34, ls: -1.4)),
                  const SizedBox(height: 16),
                  Text('Add your Movie Stack Supabase project to the app.', style: ts(15, color: C.ink2, h: 24 / 15)),
                  const SizedBox(height: 24),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(color: C.card, borderRadius: BorderRadius.circular(14), border: Border.all(color: C.line)),
                    child: Text(
                      'Open lib/env_local.dart and replace:\n\n'
                      'supabaseUrl  →  your Project URL\n'
                      'supabaseKey  →  your publishable (anon) key\n\n'
                      'Both are in Supabase → Project Settings → API. Then stop the app and run it again.',
                      style: ts(14, h: 22 / 14),
                    ),
                  ),
                ]),
              ),
            ),
          ),
        ),
      );
}
