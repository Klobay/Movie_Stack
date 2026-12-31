import 'dart:io';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'models.dart';
import 'motion.dart';
import 'services.dart';
import 'store.dart';
import 'theme.dart';
import 'title_screen.dart';
import 'widgets.dart';

String initials(String n) => n.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).take(2).map((p) => p[0].toUpperCase()).join();

class Avatar extends StatelessWidget {
  final String name;
  final String? url;
  final File? file;
  final double size, fontSize;
  const Avatar(this.name, {super.key, this.url, this.file, this.size = 68, this.fontSize = 23});
  @override
  Widget build(BuildContext c) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: C.goldDeep,
          border: Border.all(color: C.gold),
          image: file != null
              ? DecorationImage(image: FileImage(file!), fit: BoxFit.cover)
              : (url != null ? DecorationImage(image: CachedNetworkImageProvider(url!, maxWidth: 300), fit: BoxFit.cover) : null),
        ),
        child: file == null && url == null ? Center(child: Text(initials(name), style: ts(fontSize, color: C.gold, w: FontWeight.w600, ls: -0.7))) : null,
      );
}

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});
  @override
  State<ProfileScreen> createState() => _ProfileState();
}

class _ProfileState extends State<ProfileScreen> {
  Map<String, dynamic>? p;
  String? err;
  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    try {
      final r = await ProfileRepo.get();
      if (mounted) setState(() { p = r; err = null; });
    } catch (e) {
      if (mounted) setState(() => err = friendly(e));
    }
  }

  Widget _stat(String n, String label) => Expanded(
        child: MergeSemantics(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(n, style: ts(30, w: FontWeight.w700, ls: -1, h: 1.15)),
            Text(label, style: ts(13, color: C.ink2, h: 1.35)),
          ]),
        ),
      );

  Widget _ratings(List<Media> rated) {
    final by = List.generate(10, (i) => rated.where((m) => (m.rating!.round()).clamp(1, 10) == i + 1).length);
    final top = by.reduce((a, b) => a > b ? a : b);
    return Semantics(
      label: 'Ratings: ${[for (var i = 0; i < 10; i++) if (by[i] > 0) '${by[i]} titles at ${i + 1}'].join(', ')}',
      excludeSemantics: true,
      child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
        for (var i = 0; i < 10; i++)
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 2),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                TweenAnimationBuilder<double>(
                  tween: Tween(end: 4 + 76 * by[i] / top),
                  duration: const Duration(milliseconds: 600),
                  curve: Curves.easeOutCubic,
                  builder: (_, h, __) => Container(height: h, decoration: BoxDecoration(color: by[i] == 0 ? const Color(0x1FFFFFFF) : C.gold, borderRadius: BorderRadius.circular(5))),
                ),
                const SizedBox(height: 6),
                Text('${i + 1}', textScaler: MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.3), style: ts(12, color: C.muted)),
              ]),
            ),
          ),
      ]),
    );
  }

  Widget _title(String t) => Padding(padding: const EdgeInsets.only(top: 30, bottom: 12), child: Text(t, style: ts(20, w: FontWeight.w600, ls: -0.4)));

  Widget _notice(IconData icon, String text) => Padding(
        padding: const EdgeInsets.only(top: 18),
        child: DecoratedBox(
          decoration: BoxDecoration(color: C.goldDeep, borderRadius: BorderRadius.circular(18)),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [Icon(icon, size: 21, color: C.gold), const SizedBox(width: 12), Expanded(child: Text(text, style: ts(14, h: 1.45)))]),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: store,
        builder: (context, _) {
          final a = store.items, watched = a.where((m) => m.status == WatchStatus.watched).toList(), rated = a.where((m) => m.rating != null).toList();
          final minutes = watched.where((m) => !m.isTv).fold(0, (t, m) => t + (m.runtime ?? 0));
          final episodes = store.episodes.values.fold(0, (t, e) => t + e.length);
          final waiting = store.queue.where((o) => o['held'] != true).length;
          return BlurPage(
            'Profile',
            glow: store.recentlyWatched.firstOrNull?.posterUrl,
            onRefresh: () => Future.wait([load(), store.load()]),
            slivers: [
              SliverPadding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                sliver: SliverList.list(children: [
                  if (p == null && err == null)
                    const Shimmer(height: 68, radius: 18)
                  else if (p == null)
                    OutlineBtn('Couldn’t load your profile. Try again', onTap: load)
                  else
                    Bounce(
                      label: 'Edit profile',
                      onTap: () async {
                        await Navigator.push(context, slideRoute(EditProfileScreen(p!)));
                        load();
                      },
                      child: Row(children: [
                        Avatar(p!['nickname'], url: p!['avatar_url']),
                        const SizedBox(width: 16),
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(p!['nickname'], maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(22, w: FontWeight.w600, ls: -0.6)),
                            const SizedBox(height: 4),
                            Text(p!['email'] ?? '', maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(14, color: C.ink2)),
                          ]),
                        ),
                        const Icon(Icons.chevron_right_rounded, color: C.muted),
                      ]),
                    ),
                  if (store.needsMigration)
                    _notice(Icons.storage_rounded, 'Episodes, watch dates and notes are only on this phone for now. Run supabase/migrations/002_tracking.sql in the Supabase SQL editor to back them up.'),
                  if (waiting > 0 && store.offline)
                    _notice(Icons.cloud_off_rounded, waiting == 1 ? 'You’re offline. 1 change is saved here and will sync later.' : 'You’re offline. $waiting changes are saved here and will sync later.'),
                  if (store.error != null && !store.offline && a.isNotEmpty) _notice(Icons.sync_problem_rounded, 'Your last sync didn’t finish: ${store.error}'),
                  _title('What you’ve watched'),
                  Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    _stat('${watched.length}', 'titles'),
                    _stat('${(minutes / 60).round()}', 'hours of movies'),
                    _stat('$episodes', 'episodes'),
                  ]),
                  if (rated.isNotEmpty) ...[_title('Your ratings'), _ratings(rated)],
                  _title('Your library'),
                  Panel([
                    InfoRow('Watching', '${store.count(WatchStatus.watching)}', null),
                    InfoRow('Wishlist', '${store.count(WatchStatus.wishlist)}', null),
                    InfoRow('Horror watched', '${watched.where((m) => m.horror).length}', null),
                    InfoRow('Total', '${a.length}', null),
                  ]),
                  _title('Account'),
                  Panel([
                    InfoRow('Log out', '', () async {
                      if (await confirm(context, 'Log out?', 'Your library stays safe in your account.', 'Log out')) await sb.auth.signOut();
                    }),
                    InfoRow('Delete account', '', () async {
                      if (!await confirm(context, 'Delete your account?', 'This permanently removes your profile and every title in your library. This can’t be undone.', 'Delete', danger: true)) return;
                      try {
                        await ProfileRepo.deleteAccount();
                      } catch (e) {
                        if (context.mounted) toast(context, friendly(e), error: true);
                      }
                    }, color: C.danger),
                  ]),
                  const SizedBox(height: 18),
                  Text('MovieStack 2.0.0', textAlign: TextAlign.center, style: ts(12.5, color: C.muted)),
                ]),
              ),
            ],
          );
        },
      );
}

class EditProfileScreen extends StatefulWidget {
  final Map<String, dynamic> p;
  const EditProfileScreen(this.p, {super.key});
  @override
  State<EditProfileScreen> createState() => _EditState();
}

class _EditState extends State<EditProfileScreen> {
  late final _n = TextEditingController(text: widget.p['nickname']);
  late final _e = TextEditingController(text: widget.p['email'] ?? '');
  File? photo;
  bool busy = false;

  @override
  void dispose() {
    _n.dispose();
    _e.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext c) => Ambient(
        child: Scaffold(
          body: SafeArea(
            child: SingleChildScrollView(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Bounce(
                  label: 'Back',
                  onTap: () => Navigator.pop(c),
                  child: SizedBox(
                    height: 52,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      child: Row(children: [
                        const SizedBox(width: 40, height: 44, child: Icon(Icons.arrow_back_rounded, size: 20, color: C.ink)),
                        const SizedBox(width: 4),
                        Text('Profile', style: ts(14, color: C.ink2)),
                      ]),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(28, 8, 28, 28),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    const Entrance(child: ScreenTitle('Edit profile')),
                    Entrance(
                      index: 1,
                      child: Padding(
                        padding: const EdgeInsets.only(top: 32),
                        child: Center(
                          child: Column(children: [
                            ValueListenableBuilder(valueListenable: _n, builder: (_, __, ___) => Avatar(_n.text, url: widget.p['avatar_url'], file: photo, size: 88, fontSize: 30)),
                            const SizedBox(height: 14),
                            Bounce(
                              onTap: busy
                                  ? null
                                  : () async {
                                      final x = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 800, imageQuality: 85);
                                      if (x != null) setState(() => photo = File(x.path));
                                    },
                              child: SizedBox(
                                height: 32,
                                child: Row(mainAxisSize: MainAxisSize.min, children: [
                                  const Icon(Icons.photo_camera_outlined, size: 16, color: C.gold),
                                  const SizedBox(width: 8),
                                  Text('Change photo', style: ts(13, color: C.gold, w: FontWeight.w600)),
                                ]),
                              ),
                            ),
                          ]),
                        ),
                      ),
                    ),
                    const SizedBox(height: 36),
                    Entrance(index: 2, child: FormBox('Display name', 'Your nickname', _n, labelSize: 13, action: TextInputAction.done)),
                    const SizedBox(height: 24),
                    Entrance(index: 3, child: FormBox('Email', '', _e, labelSize: 13, readOnly: true)),
                    const SizedBox(height: 32),
                    Entrance(
                      index: 4,
                      child: PrimaryButton('Save changes', height: 54, fontSize: 15, weight: FontWeight.w600, busy: busy, onTap: () async {
                        final problem = validateNickname(_n.text);
                        if (problem != null) {
                          toast(context, problem, error: true);
                          return;
                        }
                        setState(() => busy = true);
                        try {
                          await ProfileRepo.save(_n.text.trim(), photo: photo);
                          if (!mounted) return;
                          toast(context, 'Profile updated');
                          Navigator.pop(context);
                        } catch (e) {
                          if (mounted) {
                            toast(context, friendly(e), error: true);
                            setState(() => busy = false);
                          }
                        }
                      }),
                    ),
                  ]),
                ),
              ]),
            ),
          ),
        ),
      );
}
