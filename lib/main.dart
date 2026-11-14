import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'auth_screens.dart';
import 'home_screens.dart';
import 'services.dart';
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
    anonKey: Env.supabaseKey,
    authOptions: const FlutterAuthClientOptions(authFlowType: AuthFlowType.pkce),
  );
  runApp(const MovieStackApp());
}

class MovieStackApp extends StatelessWidget {
  const MovieStackApp({super.key});
  @override
  Widget build(BuildContext c) => MaterialApp(
        title: 'MovieStack',
        debugShowCheckedModeBanner: false,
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

class AuthGate extends StatelessWidget {
  const AuthGate({super.key});
  @override
  Widget build(BuildContext c) => StreamBuilder<AuthState>(
        stream: sb.auth.onAuthStateChange,
        builder: (c, __) {
          if (sb.auth.currentSession == null) {
            store.clear();
            return const WelcomeScreen();
          }
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (c.mounted) Navigator.of(c).popUntil((r) => r.isFirst);
          });
          return const Shell();
        },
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
