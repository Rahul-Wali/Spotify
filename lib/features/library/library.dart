import '../discovery/collection.dart';
import '../discovery/access.dart';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../shared/widgets.dart';
import 'edit.dart';
import '../../shared/session.dart';
import '../catalog/domain/catalog.dart';

class Library extends ConsumerStatefulWidget {
  const Library({super.key});
  @override
  ConsumerState<Library> createState() => _LibraryState();
}

class _LibraryState extends ConsumerState<Library> {
  int tab = 0;
  bool alpha = false;
  @override
  Widget build(BuildContext c) {
    final s = ref.watch(sessionProvider);
    final online = ref.watch(discoveryProvider) != null;
    final selected = tab == 6 && !online ? 0 : tab;
    final tabs = [
      'Liked songs',
      'Playlists',
      'Albums',
      'Artists',
      'Recent',
      'Offline',
      if (online) 'YouTube',
    ];
    final entries = [
      s.resolve(Kind.song, s.liked),
      [...s.playlists],
      s.resolve(Kind.album, s.saved),
      s.resolve(Kind.artist, s.followed),
      s.resolve(Kind.song, s.recent),
      s.resolve(Kind.song, s.offline.keys.toList()),
    ][selected == 6 ? 0 : selected];
    if (alpha) {
      entries.sort(
        (a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()),
      );
    }
    return Scaffold(
      appBar: AppBar(
        title: label('Your Library', size: 24),
        actions: [
          if (online)
            action(
              'YouTube library',
              Icons.video_library_outlined,
              () => setState(() => tab = 6),
            ),
          if (selected == 6)
            action(
              'New YouTube playlist',
              Icons.add,
              () => nameOnlineList(c, ref.read(onlineLibrary)),
            )
          else ...[
            action('New playlist', Icons.add, () async {
              final value = await editMix(c, s);
              if (value != null && mounted) setState(() => tab = 1);
            }),
            action(
              alpha ? 'Newest first' : 'Sort A–Z',
              alpha ? Icons.history : Icons.sort_by_alpha,
              () => setState(() => alpha = !alpha),
            ),
          ],
        ],
      ),
      body: Column(
        children: [
          SizedBox(
            height: 60,
            child: ListView.separated(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              scrollDirection: Axis.horizontal,
              itemCount: tabs.length,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (_, i) => ChoiceChip(
                selected: selected == i,
                label: Text(tabs[i]),
                onSelected: (_) => setState(() => tab = i),
              ),
            ),
          ),
          for (final job in s.pending.entries)
            ListTile(
              title: label(
                s.resolve(Kind.song, [job.key]).firstOrNull?.title ??
                    'Downloading',
              ),
              subtitle: LinearProgressIndicator(value: job.value),
            ),
          if (selected == 6)
            const Expanded(child: OnlineCollections())
          else
            Expanded(
              child: entries.isEmpty
                  ? empty(
                      [
                        'Tap the heart on a song to keep it here.',
                        'Create a playlist for your favorite tracks.',
                        'Save albums to see them here.',
                        'Follow an artist to see them here.',
                        'Your listening history will appear here.',
                        'Download eligible songs to play offline.',
                      ][selected],
                    )
                  : ListView.builder(
                      itemCount: entries.length,
                      itemBuilder: (_, i) =>
                          MusicTile(entries[i], group: entries),
                    ),
            ),
        ],
      ),
    );
  }
}
