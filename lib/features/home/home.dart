import '../discovery/discovery.dart';
import '../discovery/access.dart';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/theme.dart';
import '../../shared/widgets.dart';
import '../../shared/session.dart';
import '../catalog/domain/catalog.dart';

class Home extends ConsumerWidget {
  const Home({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(sessionProvider);
    final hour = DateTime.now().hour;
    final greeting = hour < 12
        ? 'Good morning'
        : hour < 18
        ? 'Good afternoon'
        : 'Good evening';
    List<Entry> group(Kind kind) =>
        s.home.where((e) => e.kind == kind).toList();
    final songs = group(Kind.song),
        mixes = group(Kind.playlist),
        albums = group(Kind.album);
    final fresh = [...albums]..sort((a, b) => b.date.compareTo(a.date));
    final fav = s
        .resolve(Kind.song, [...s.liked, ...s.recent])
        .map((e) => e.artist)
        .toSet();
    final recommended = [
      ...songs.where((e) => fav.contains(e.artist)),
      ...songs.where((e) => !fav.contains(e.artist)),
    ];
    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomCenter,
          colors: [Color(0xff163128), ink],
          stops: [0, .44],
        ),
      ),
      child: SafeArea(
        bottom: false,
        child: RefreshIndicator(
          onRefresh: s.init,
          child: ListView(
            key: const PageStorageKey('home'),
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 16, 16, 20),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Row(
                            children: [
                              Icon(
                                Icons.graphic_eq_rounded,
                                color: mint,
                                size: 22,
                              ),
                              SizedBox(width: 6),
                              Text(
                                'P U L S E',
                                style: TextStyle(
                                  color: mint,
                                  fontWeight: FontWeight.w800,
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          label(
                            s.username == 'Guest'
                                ? greeting
                                : 'Hi, ${s.username}',
                            size: 28,
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'Profile',
                      onPressed: () => context.push('/profile'),
                      icon: s.avatar.isNotEmpty
                          ? Art(s.avatar, circle: true, size: 42)
                          : CircleAvatar(
                              backgroundColor: raised,
                              child: Text(
                                s.username.characters.first.toUpperCase(),
                                style: const TextStyle(color: mint),
                              ),
                            ),
                    ),
                  ],
                ),
              ),
              if (s.loading)
                const LinearProgressIndicator()
              else if (s.error != null)
                empty(s.error!, retry: s.init)
              else if (s.home.isEmpty)
                empty('The catalog is empty.')
              else ...[
                if (mixes.isNotEmpty) Featured(mixes.first),
                const DiscoveryCharts(),
                Shelf('Recently played', s.resolve(Kind.song, s.recent)),
                Shelf('Made for you', recommended),
                if (s.plays.values.any((count) => count > 1))
                  Shelf('Your most played', s.resolve(Kind.song, s.mostPlayed)),
                Shelf('Featured playlists', mixes),
                heading(
                  ref.watch(discoveryProvider) == null
                      ? 'Trending now'
                      : 'Pulse picks',
                ),
                ...songs.take(5).map((e) => MusicTile(e, group: songs)),
                Shelf('Popular albums', albums),
                Shelf('Artists to explore', group(Kind.artist)),
                Shelf('New releases', fresh),
                heading('Explore by mood'),
                Categories(songs),
                const SizedBox(height: 24),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class Featured extends ConsumerWidget {
  final Entry e;
  const Featured(this.e, {super.key});
  @override
  Widget build(BuildContext c, WidgetRef ref) {
    final s = ref.watch(sessionProvider);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: InkWell(
        onTap: () => openEntry(c, s, e),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(22),
          child: Stack(
            alignment: Alignment.bottomLeft,
            children: [
              SizedBox(
                width: double.infinity,
                height: 200,
                child: FittedBox(
                  fit: BoxFit.cover,
                  child: Art(e.art, size: 400),
                ),
              ),
              const Positioned.fill(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.bottomLeft,
                      end: Alignment.topRight,
                      colors: [Colors.black, Colors.transparent],
                    ),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(20),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Expanded(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'EDITOR’S PICK',
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              letterSpacing: 2,
                              fontSize: 11,
                            ),
                          ),
                          const SizedBox(height: 6),
                          label(e.title, size: 28),
                          label(e.label, size: 13),
                        ],
                      ),
                    ),
                    const CircleAvatar(
                      backgroundColor: mint,
                      radius: 23,
                      child: Icon(Icons.arrow_forward, color: ink),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class Categories extends StatelessWidget {
  final List<Entry> songs;
  const Categories(this.songs, {super.key});
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 20),
    child: Wrap(
      spacing: 8,
      runSpacing: 4,
      children: [
        for (final g
            in songs.map((e) => e.genre).where((g) => g.isNotEmpty).toSet())
          ActionChip(
            label: Text(g),
            onPressed: () =>
                context.push('/browse?q=${Uri.encodeQueryComponent(g)}'),
          ),
      ],
    ),
  );
}
