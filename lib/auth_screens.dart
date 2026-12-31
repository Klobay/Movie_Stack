import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'brand.dart';
import 'models.dart';
import 'motion.dart';
import 'services.dart';
import 'theme.dart';
import 'widgets.dart';

const _posters = ['assets/welcome/interstellar.jpg', 'assets/welcome/inception.jpg', 'assets/welcome/detachment.jpg'];

class WelcomeScreen extends StatefulWidget {
  const WelcomeScreen({super.key});
  @override
  State<WelcomeScreen> createState() => _WelcomeState();
}

class _WelcomeState extends State<WelcomeScreen> {
  final top = ValueNotifier<String>(_posters.first);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    for (final p in _posters) {
      unawaited(precacheImage(posterImage(p, 440), context));
    }
  }

  @override
  void dispose() {
    top.dispose();
    super.dispose();
  }

  void _go(bool signUp) => Navigator.push(context, slideRoute<void>(AuthScreen(signUp: signUp, poster: top.value)));

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: C.bg,
        body: Stack(fit: StackFit.expand, children: [
          ValueListenableBuilder(valueListenable: top, builder: (_, p, __) => PosterGlow(p, strength: 0.8)),
          SafeArea(
            child: LayoutBuilder(
              builder: (_, box) => SingleChildScrollView(
                child: ConstrainedBox(
                  constraints: BoxConstraints(minHeight: box.maxHeight),
                  child: Column(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(24, 14, 24, 0),
                      child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                        const Hero(tag: 'mark', child: Mark(size: 34)),
                        const SizedBox(width: 9),
                        Flexible(child: Text('MovieStack', maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(20, w: FontWeight.w700, ls: -0.6))),
                      ]),
                    ),
                    Entrance(
                      index: 1,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 24),
                        child: PosterDeck(_posters, height: (box.maxHeight * 0.44).clamp(200, 420), onTop: (p) => top.value = p),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(24, 0, 24, 18),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 460),
                        child: Column(children: [
                          Entrance(index: 2, child: Text('Everything you watch, in one place', textAlign: TextAlign.center, style: ts(32, w: FontWeight.w700, ls: -1.1, h: 1.14))),
                          const SizedBox(height: 10),
                          Entrance(index: 3, child: Text('Movies and shows, episode by episode.', textAlign: TextAlign.center, style: ts(16, color: C.ink2, h: 1.45))),
                          const SizedBox(height: 26),
                          Entrance(index: 4, child: PrimaryButton('Get started', onTap: () => _go(true))),
                          Entrance(
                            index: 5,
                            child: Bounce(
                              onTap: () => _go(false),
                              child: ConstrainedBox(
                                constraints: const BoxConstraints(minHeight: 54),
                                child: Center(heightFactor: 1, child: Text('I already have an account', textAlign: TextAlign.center, style: ts(15, w: FontWeight.w600))),
                              ),
                            ),
                          ),
                        ]),
                      ),
                    ),
                  ]),
                ),
              ),
            ),
          ),
        ]),
      );
}

/// A stack of posters. The top one gets its tick and slides to the back, by itself or by a swipe.
class PosterDeck extends StatefulWidget {
  final List<String> posters;
  final double height;
  final ValueChanged<String> onTop;
  const PosterDeck(this.posters, {super.key, required this.height, required this.onTop});
  @override
  State<PosterDeck> createState() => _PosterDeckState();
}

class _PosterDeckState extends State<PosterDeck> with SingleTickerProviderStateMixin {
  /// Counts the posters that have gone by. Halfway between two whole numbers, one is on its way.
  late final p = AnimationController.unbounded(vsync: this)..addListener(_report);
  Timer? timer;
  int shown = 0;
  bool still = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    still = MediaQuery.disableAnimationsOf(context);
    timer?.cancel();
    if (!still && TickerMode.valuesOf(context).enabled) _wait();
  }

  void _wait() {
    timer?.cancel();
    if (!still) timer = Timer(const Duration(milliseconds: 2600), () => _to(p.value.roundToDouble() + 1));
  }

  Future<void> _to(double v) async {
    timer?.cancel();
    try {
      await p.animateTo(v, duration: const Duration(milliseconds: 620), curve: Curves.easeInOutCubic).orCancel;
      if (mounted) _wait();
    } on TickerCanceled {
      // A finger took over.
    }
  }

  void _report() {
    final now = p.value.round() % widget.posters.length;
    if (now == shown) return;
    shown = now;
    widget.onTop(widget.posters[now]);
  }

  @override
  void dispose() {
    timer?.cancel();
    p.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final h = widget.height, w = h / 1.5, n = widget.posters.length;
    final cards = [
      for (final path in widget.posters)
        RepaintBoundary(
          child: DecoratedBox(
            decoration: BoxDecoration(borderRadius: BorderRadius.circular(22), boxShadow: const [BoxShadow(color: Color(0x80000000), blurRadius: 30, offset: Offset(0, 14))]),
            child: SizedBox(width: w, height: h, child: Cover(path, radius: 22, px: 440)),
          ),
        ),
    ];
    return ExcludeSemantics(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onHorizontalDragStart: (_) {
          timer?.cancel();
          p.stop();
        },
        onHorizontalDragUpdate: (d) => p.value -= d.delta.dx / (w * 1.6),
        onHorizontalDragEnd: (d) {
          final v = d.velocity.pixelsPerSecond.dx;
          _to(v < -300 ? p.value.ceilToDouble() : (v > 300 ? p.value.floorToDouble() : p.value.roundToDouble()));
        },
        child: SizedBox(
          height: h,
          width: double.infinity,
          child: AnimatedBuilder(
            animation: p,
            builder: (_, __) {
              // 0 is the top of the stack, 1 the one under it. Just below n is the one leaving.
              final depth = [for (var i = 0; i < n; i++) (i - p.value) % n];
              double behind(int i) => depth[i] > n - 0.5 ? -1 : depth[i];
              final order = [for (var i = 0; i < n; i++) i]..sort((a, b) => behind(b).compareTo(behind(a)));
              return Stack(alignment: Alignment.center, clipBehavior: Clip.none, children: [
                for (final i in order)
                  () {
                    final d = depth[i], leaving = d > n - 1 ? n - d : 0.0, rest = leaving > 0 ? leaving * (n - 1) : d;
                    final out = math.sin(math.pi * leaving);
                    return Transform(
                      key: ValueKey(i),
                      alignment: Alignment.center,
                      transform: Matrix4.translationValues(rest * w * 0.17 - out * w * 0.95, rest * h * 0.012, 0)
                        ..rotateZ(rest * 0.075 - out * 0.16)
                        ..scaleByDouble(1 - rest * 0.09, 1 - rest * 0.09, 1, 1),
                      child: Stack(children: [
                        cards[i],
                        Positioned(
                          right: 12,
                          top: 12,
                          child: Transform.scale(
                            scale: Curves.easeOutBack.transform((leaving * 5).clamp(0, 1)) * (1 - ((leaving - 0.6) * 4).clamp(0, 1)),
                            child: Container(width: 40, height: 40, decoration: const BoxDecoration(color: C.gold, shape: BoxShape.circle), child: const Icon(Icons.check_rounded, color: C.onGold, size: 24)),
                          ),
                        ),
                      ]),
                    );
                  }(),
              ]);
            },
          ),
        ),
      ),
    );
  }
}

mixin AuthHelpers<T extends StatefulWidget> on State<T> {
  bool busy = false;

  /// What the server said, shown above the button.
  String? problem;

  Future<void> run(Future<void> Function() f) async {
    if (busy) return;
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      busy = true;
      problem = null;
    });
    try {
      await f();
    } catch (e) {
      if (mounted) {
        unawaited(HapticFeedback.mediumImpact());
        setState(() => problem = friendly(e));
      }
    }
    if (mounted) setState(() => busy = false);
  }
}

/// What every sign-in screen looks like: the poster's colours, the logo and a title.
class AuthFrame extends StatelessWidget {
  final String title, poster;
  final String? detail;
  final List<Widget> children;
  final VoidCallback? onBack;
  const AuthFrame(this.title, {super.key, this.detail, required this.children, this.onBack, this.poster = 'assets/welcome/interstellar.jpg'});
  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: C.bg,
        body: Stack(fit: StackFit.expand, children: [
          Positioned(left: 0, right: 0, top: 0, height: MediaQuery.sizeOf(context).height * 0.6, child: PosterGlow(poster, strength: 0.7)),
          SafeArea(
            bottom: false,
            child: SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(24, 8, 24, MediaQuery.paddingOf(context).bottom + 24),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 460),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    SizedBox(
                      height: 56,
                      child: Stack(children: [
                        if (onBack != null) Align(alignment: Alignment.centerLeft, child: GlassButton(Icons.arrow_back_rounded, 'Back', onBack!)),
                        const Center(child: Hero(tag: 'mark', child: Mark(size: 44))),
                      ]),
                    ),
                    const SizedBox(height: 30),
                    AnimatedSwitcher(
                      duration: const Duration(milliseconds: 240),
                      child: Column(key: ValueKey(title), children: [
                        Semantics(header: true, child: Text(title, textAlign: TextAlign.center, style: ts(31, w: FontWeight.w700, ls: -1, h: 1.15))),
                        if (detail != null) Padding(padding: const EdgeInsets.only(top: 10), child: Text(detail!, textAlign: TextAlign.center, style: ts(16, color: C.ink2, h: 1.45))),
                      ]),
                    ),
                    const SizedBox(height: 28),
                    ...children,
                  ]),
                ),
              ),
            ),
          ),
        ]),
      );
}

/// Opens and closes parts of a form in place.
class _Fold extends StatelessWidget {
  final bool open;
  final Widget child;
  const _Fold(this.open, this.child);
  @override
  Widget build(BuildContext context) => AnimatedSize(
        duration: const Duration(milliseconds: 240),
        curve: Curves.easeOutCubic,
        alignment: Alignment.topCenter,
        child: AnimatedSwitcher(
          duration: const Duration(milliseconds: 200),
          layoutBuilder: (now, _) => now ?? const SizedBox(width: double.infinity),
          child: open ? child : const SizedBox(width: double.infinity),
        ),
      );
}

enum _Step { logIn, signUp, reset, sent }

/// Log in, sign up and reset a password, all on one page.
class AuthScreen extends StatefulWidget {
  final bool signUp;
  final String poster;
  const AuthScreen({super.key, this.signUp = false, this.poster = 'assets/welcome/interstellar.jpg'});
  @override
  State<AuthScreen> createState() => _AuthState();
}

class _AuthState extends State<AuthScreen> with AuthHelpers {
  final name = TextEditingController(), email = TextEditingController(), password = TextEditingController();
  late _Step step = widget.signUp ? _Step.signUp : _Step.logIn;
  _Step cameFrom = _Step.logIn;
  String? nameError, emailError, passwordError;

  @override
  void dispose() {
    name.dispose();
    email.dispose();
    password.dispose();
    super.dispose();
  }

  void _show(_Step s) => setState(() {
        step = s;
        nameError = emailError = passwordError = problem = null;
      });

  void _back() {
    if (step == _Step.reset || step == _Step.sent) {
      _show(cameFrom);
    } else {
      Navigator.pop(context);
    }
  }

  void _submit() {
    if (busy) return;
    setState(() {
      nameError = step == _Step.signUp ? validateNickname(name.text) : null;
      emailError = validateEmail(email.text);
      passwordError = switch (step) {
        _Step.signUp => validatePassword(password.text),
        _Step.logIn => password.text.isEmpty ? 'Enter your password' : null,
        _ => null,
      };
    });
    if (nameError != null || emailError != null || passwordError != null) {
      HapticFeedback.mediumImpact();
      return;
    }
    final mail = email.text.trim();
    run(() async {
      switch (step) {
        case _Step.logIn:
          await sb.auth.signInWithPassword(email: mail, password: password.text);
          TextInput.finishAutofillContext();
        case _Step.signUp:
          final r = await sb.auth.signUp(email: mail, password: password.text, data: {'nickname': name.text.trim()}, emailRedirectTo: Env.redirect);
          TextInput.finishAutofillContext();
          if (r.session == null && mounted) {
            cameFrom = _Step.logIn;
            _show(_Step.sent);
          }
        case _Step.reset:
          await sb.auth.resetPasswordForEmail(mail, redirectTo: Env.redirect);
          if (mounted) _show(_Step.sent);
        case _Step.sent:
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final entering = step == _Step.logIn || step == _Step.signUp;
    return PopScope(
      canPop: entering,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back();
      },
      child: AuthFrame(
        switch (step) {
          _Step.logIn => 'Welcome back',
          _Step.signUp => 'Create your account',
          _Step.reset => 'Reset your password',
          _Step.sent => 'Check your email',
        },
        detail: switch (step) {
          _Step.reset => 'We’ll email you a link to choose a new one.',
          _Step.sent => 'We sent a link to ${email.text.trim()}. Open it on this phone.',
          _ => null,
        },
        poster: widget.poster,
        onBack: _back,
        children: [
          _Fold(
            entering,
            Padding(
              padding: const EdgeInsets.only(bottom: 24),
              child: Segmented<bool>(const [(true, 'Sign up', null), (false, 'Log in', null)], step == _Step.signUp, (v) => _show(v ? _Step.signUp : _Step.logIn), fill: C.ink),
            ),
          ),
          AutofillGroup(
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              _Fold(
                step == _Step.signUp,
                Padding(padding: const EdgeInsets.only(bottom: 18), child: FormBox('Nickname', name, error: nameError, autofill: const [AutofillHints.nickname])),
              ),
              _Fold(
                step != _Step.sent,
                FormBox('Email', email, keyboardType: TextInputType.emailAddress, error: emailError, autofill: const [AutofillHints.email], action: step == _Step.reset ? TextInputAction.done : TextInputAction.next, onSubmitted: step == _Step.reset ? (_) => _submit() : null),
              ),
              _Fold(
                entering,
                Padding(
                  padding: const EdgeInsets.only(top: 18),
                  child: FormBox('Password', password, obscure: true, error: passwordError, autofill: [step == _Step.signUp ? AutofillHints.newPassword : AutofillHints.password], action: TextInputAction.done, onSubmitted: (_) => _submit()),
                ),
              ),
            ]),
          ),
          _Fold(
            step == _Step.logIn,
            Align(
              alignment: Alignment.centerRight,
              child: Bounce(
                onTap: () {
                  cameFrom = _Step.logIn;
                  _show(_Step.reset);
                },
                child: ConstrainedBox(constraints: const BoxConstraints(minHeight: 46), child: Align(widthFactor: 1, heightFactor: 1, child: Text('Forgot your password?', style: ts(14.5, color: C.gold, w: FontWeight.w600)))),
              ),
            ),
          ),
          SizedBox(height: step == _Step.logIn ? 8 : 24),
          _Fold(problem != null, Padding(padding: const EdgeInsets.only(bottom: 14), child: Text(problem ?? '', textAlign: TextAlign.center, style: ts(14.5, color: C.danger, h: 1.4)))),
          PrimaryButton(
              switch (step) {
                _Step.logIn => 'Log in',
                _Step.signUp => 'Create account',
                _Step.reset => 'Send the link',
                _Step.sent => 'Back to log in',
              },
              busy: busy,
              onTap: step == _Step.sent ? () => _show(_Step.logIn) : _submit),
          _Fold(
            entering,
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: OutlineBtn('Continue with Google', height: 56, radius: 18, fontSize: 16, weight: FontWeight.w600, border: Colors.transparent, background: const Color(0x17FFFFFF), leading: const GoogleMark(), onTap: busy ? null : () => run(() => sb.auth.signInWithOAuth(OAuthProvider.google, redirectTo: Env.redirect, authScreenLaunchMode: LaunchMode.externalApplication))),
            ),
          ),
        ],
      ),
    );
  }
}

/// Where the link in the recovery email ends up.
class NewPasswordScreen extends StatefulWidget {
  final VoidCallback onDone;
  const NewPasswordScreen({super.key, required this.onDone});
  @override
  State<NewPasswordScreen> createState() => _NewPasswordState();
}

class _NewPasswordState extends State<NewPasswordScreen> with AuthHelpers {
  final first = TextEditingController(), again = TextEditingController();
  String? firstError, againError;

  @override
  void dispose() {
    first.dispose();
    again.dispose();
    super.dispose();
  }

  void _submit() {
    if (busy) return;
    setState(() {
      firstError = validatePassword(first.text);
      againError = firstError == null && first.text != again.text ? 'The two passwords don’t match' : null;
    });
    if (firstError != null || againError != null) return;
    run(() async {
      await sb.auth.updateUser(UserAttributes(password: first.text));
      if (mounted) toast(context, 'Password changed');
      widget.onDone();
    });
  }

  @override
  Widget build(BuildContext context) => AuthFrame('Choose a new password', children: [
        FormBox('New password', first, obscure: true, error: firstError, autofill: const [AutofillHints.newPassword]),
        const SizedBox(height: 18),
        FormBox('Repeat it', again, obscure: true, error: againError, autofill: const [AutofillHints.newPassword], action: TextInputAction.done, onSubmitted: (_) => _submit()),
        const SizedBox(height: 24),
        _Fold(problem != null, Padding(padding: const EdgeInsets.only(bottom: 14), child: Text(problem ?? '', textAlign: TextAlign.center, style: ts(14.5, color: C.danger, h: 1.4)))),
        PrimaryButton('Save password', busy: busy, onTap: _submit),
        Bounce(
          onTap: widget.onDone,
          child: ConstrainedBox(constraints: const BoxConstraints(minHeight: 54), child: Center(heightFactor: 1, child: Text('Keep my old one', style: ts(15, w: FontWeight.w600)))),
        ),
      ]);
}
