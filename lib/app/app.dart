import '../features/discovery/player.dart';
import '../features/discovery/collection.dart';
import '../features/profile/profile.dart';
import '../features/player/lyrics.dart';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../shared/session.dart';

import 'package:go_router/go_router.dart';

import 'theme.dart';
import '../features/home/home.dart';
import '../features/search/search.dart';
import '../features/library/library.dart';
import '../features/player/player.dart';
import '../features/catalog/details.dart';

class Pulse extends ConsumerStatefulWidget {
  const Pulse({super.key});
  @override
  ConsumerState<Pulse> createState() => _PulseState();
}

class _PulseState extends ConsumerState<Pulse> {
  late final router = GoRouter(
    routes: [
      StatefulShellRoute.indexedStack(
        builder: (_, _, shell) => Shell(shell),
        branches: [
          for (final (path, page) in [
            ('/', const Home()),
            ('/search', const SearchScreen()),
            ('/library', const Library()),
          ])
            StatefulShellBranch(
              routes: [GoRoute(path: path, builder: (_, _) => page)],
            ),
        ],
      ),
      GoRoute(
        path: '/item/:kind/:id',
        builder: (_, state) => Details(state.uri.path),
      ),
      GoRoute(
        path: '/browse',
        builder: (_, state) => SearchScreen(
          initial: state.uri.queryParameters['q'] ?? '',
          mixId: state.uri.queryParameters['mix'],
        ),
      ),
      GoRoute(
        path: '/player',
        pageBuilder: (_, state) => CustomTransitionPage(
          key: state.pageKey,
          child: const Player(),
          transitionsBuilder: (_, animation, _, child) => SlideTransition(
            position: Tween(begin: const Offset(0, 1), end: Offset.zero)
                .animate(
                  CurvedAnimation(
                    parent: animation,
                    curve: Curves.easeOutCubic,
                  ),
                ),
            child: child,
          ),
        ),
      ),
      GoRoute(
        path: '/youtube',
        builder: (_, state) => OnlinePlayer(state.extra! as OnlineQueue),
      ),
      GoRoute(
        path: '/youtube-list',
        builder: (_, state) => SavedOnline(state.extra! as String),
      ),
      GoRoute(path: '/profile', builder: (_, _) => const Profile()),
      GoRoute(path: '/lyrics', builder: (_, _) => const Lyrics()),
      GoRoute(path: '/queue', builder: (_, _) => const QueueScreen()),
    ],
  );
  @override
  void dispose() {
    router.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MaterialApp.router(
    scaffoldMessengerKey: ref.read(sessionProvider).messenger,
    title: 'Pulse Music',
    routerConfig: router,
    theme: pulseTheme(),
    debugShowCheckedModeBanner: false,
  );
}

class Shell extends StatelessWidget {
  final StatefulNavigationShell shell;
  const Shell(this.shell, {super.key});
  @override
  Widget build(BuildContext c) => Scaffold(
    body: shell,
    bottomNavigationBar: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const MiniPlayer(),
        NavigationBar(
          height: 68,
          backgroundColor: ink,
          indicatorColor: const Color(0xff1c4938),
          selectedIndex: shell.currentIndex,
          onDestinationSelected: (index) => shell.goBranch(index),
          destinations: const [
            NavigationDestination(
              icon: Icon(Icons.home_outlined),
              selectedIcon: Icon(Icons.home, color: mint),
              label: 'Home',
            ),
            NavigationDestination(
              icon: Icon(Icons.search),
              selectedIcon: Icon(Icons.search, color: mint),
              label: 'Search',
            ),
            NavigationDestination(
              icon: Icon(Icons.library_music_outlined),
              selectedIcon: Icon(Icons.library_music, color: mint),
              label: 'Your Library',
            ),
          ],
        ),
      ],
    ),
  );
}
