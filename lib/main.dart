import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'auth_screens.dart';
import 'brand.dart';
import 'home_screens.dart';
import 'services.dart';
import 'store.dart';
import 'theme.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  SystemChrome.setSystemUIOverlayStyle(overlayStyle);
  if (!Env.configured) {
    runApp(const SetupNeededApp());
    return;
  }
  runApp(MovieStackApp(
    ready: Supabase.initialize(
      url: Env.supabaseUrl,
      publishableKey: Env.supabaseKey,
      authOptions: const FlutterAuthClientOptions(authFlowType: AuthFlowType.pkce),
    ),
  ));
}

final messenger = GlobalKey<ScaffoldMessengerState>();

class MovieStackApp extends StatelessWidget {
  /// The opening animation plays until this is done, and a little after.
  final Future<void>? ready;
  const MovieStackApp({super.key, this.ready});
  @override
  Widget build(BuildContext c) => MaterialApp(
        title: 'MovieStack',
        debugShowCheckedModeBanner: false,
        scaffoldMessengerKey: messenger,
        theme: buildTheme(),
        scrollBehavior: const _NoGlow(),
        home: ready == null ? const AuthGate() : Opening(ready: ready!, builder: (_) => const AuthGate()),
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
        duration: const Duration(milliseconds: 280),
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
        home: Scaffold(
          backgroundColor: C.bg,
          body: SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(28),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Mark(size: 48),
                const SizedBox(height: 28),
                Text('One more step', style: ts(32, w: FontWeight.w700, ls: -1)),
                const SizedBox(height: 14),
                Text(
                  'Open lib/env_local.dart and fill in your Supabase project’s URL and publishable key. '
                  'Both are in Supabase under Project Settings, API. Then stop the app and run it again.',
                  style: ts(16, color: C.ink2, h: 1.5),
                ),
              ]),
            ),
          ),
        ),
      );
}
