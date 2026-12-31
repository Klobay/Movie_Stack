import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'discover_screen.dart';
import 'library_screen.dart';
import 'motion.dart';
import 'profile_screen.dart';
import 'store.dart';
import 'theme.dart';
import 'widgets.dart';

void goToTab(BuildContext c, int i) => c.findAncestorStateOfType<_ShellState>()?.go(i);

class Shell extends StatefulWidget {
  const Shell({super.key});
  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  int i = 0;

  /// Tabs are built the first time they are opened.
  final opened = {0};
  DateTime loaded = DateTime.now();
  late final AppLifecycleListener life;

  @override
  void initState() {
    super.initState();
    unawaited(store.load());
    life = AppLifecycleListener(
        onPause: () => unawaited(store.saveNow()),
        onResume: () {
          final now = DateTime.now();
          if (store.queue.isEmpty && now.difference(loaded).inMinutes < 5) return;
          loaded = now;
          unawaited(store.load());
        });
  }

  @override
  void dispose() {
    life.dispose();
    super.dispose();
  }

  void go(int v) {
    if (v == i) return;
    HapticFeedback.selectionClick();
    setState(() {
      i = v;
      opened.add(v);
    });
  }

  @override
  Widget build(BuildContext c) {
    const tabs = [LibraryScreen(), DiscoverScreen(), ProfileScreen()];
    return PopScope(
      canPop: i == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) setState(() => i = 0);
      },
      child: Recede(
        child: BackdropGroup(
          child: Scaffold(
            backgroundColor: C.bg,
            extendBody: true,
            body: Stack(fit: StackFit.expand, children: [
              for (final k in opened)
                Offstage(
                  key: ValueKey(k),
                  offstage: k != i,
                  child: TickerMode(
                    enabled: k == i,
                    child: ExcludeFocus(
                      excluding: k != i,
                      child: HeroMode(
                        enabled: k == i,
                        child: AnimatedOpacity(opacity: k == i ? 1 : 0.2, duration: Duration(milliseconds: k == i ? 180 : 0), curve: Curves.easeOut, child: RepaintBoundary(child: tabs[k])),
                      ),
                    ),
                  ),
                ),
            ]),
            bottomNavigationBar: GlassNav(i, go),
          ),
        ),
      ),
    );
  }
}

/// The floating menu. What scrolls behind it is blurred, and the highlight slides between tabs.
class GlassNav extends StatelessWidget {
  final int index;
  final ValueChanged<int> onSelect;
  const GlassNav(this.index, this.onSelect, {super.key});
  @override
  Widget build(BuildContext context) {
    const items = [(Icons.video_library_outlined, Icons.video_library_rounded, 'Library'), (Icons.explore_outlined, Icons.explore_rounded, 'Discover'), (Icons.person_outline_rounded, Icons.person_rounded, 'Profile')];
    final scaler = MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.25);
    return SafeArea(
      top: false,
      minimum: const EdgeInsets.only(bottom: 14),
      child: Align(
        heightFactor: 1,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 312),
          child: DecoratedBox(
            decoration: BoxDecoration(borderRadius: BorderRadius.circular(34), boxShadow: const [BoxShadow(color: Color(0x66000000), blurRadius: 28, offset: Offset(0, 10))]),
            child: Glass(
              radius: 34,
              child: Padding(
                padding: const EdgeInsets.all(5),
                child: SizedBox(
                  height: 58,
                  child: Stack(children: [
                    AnimatedAlign(
                      duration: const Duration(milliseconds: 220),
                      curve: Curves.easeOutCubic,
                      alignment: Alignment(index - 1.0, 0),
                      child: FractionallySizedBox(widthFactor: 1 / 3, heightFactor: 1, child: DecoratedBox(decoration: BoxDecoration(color: const Color(0x21FFFFFF), borderRadius: BorderRadius.circular(29)))),
                    ),
                    Row(children: [
                      for (final (k, (off, on, label)) in items.indexed)
                        Expanded(
                          child: Bounce(
                            onTap: () => onSelect(k),
                            label: label,
                            selected: index == k,
                            child: Center(
                              child: Column(mainAxisSize: MainAxisSize.min, children: [
                                AnimatedSwitcher(duration: const Duration(milliseconds: 200), child: Icon(index == k ? on : off, key: ValueKey(index == k), size: 25, color: index == k ? C.gold : C.ink)),
                                Text(label, maxLines: 1, softWrap: false, overflow: TextOverflow.visible, textScaler: scaler, style: ts(11.5, w: FontWeight.w600, color: index == k ? C.gold : C.ink, h: 1.3)),
                              ]),
                            ),
                          ),
                        ),
                    ]),
                  ]),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
