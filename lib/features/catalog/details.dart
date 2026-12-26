import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../app/theme.dart';
import '../../shared/session.dart';
import '../../shared/widgets.dart';
import 'domain/catalog.dart';
import '../library/edit.dart';
import '../player/player.dart';

class Details extends ConsumerStatefulWidget {
  final String path;
  const Details(this.path, {super.key});
  @override
  ConsumerState<Details> createState() => _DetailsState();
}

class _DetailsState extends ConsumerState<Details> {
  bool busy = true, failed = false;
  List<String>? order;
  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    final s = ref.read(sessionProvider);
    setState(() {
      busy = true;
      failed = false;
    });
    try {
      final parts = widget.path.split('/');
      if (s.cache[widget.path] == null) {
        s.remember(
          await s.catalog.lookup(Kind.values.byName(parts[2]), [parts.last]),
        );
      }
      final e = s.cache[widget.path]!;
      final fetched = await s.catalog.details(e);
      s.remember(fetched);
      if (e.kind != Kind.playlist) {
        order = fetched
            .where(
              (v) =>
                  v.kind == Kind.song &&
                  (e.kind == Kind.album ? v.album == e.id : v.artist == e.id),
            )
            .map((v) => v.id)
            .toList();
      }
    } catch (_) {
      failed = true;
    }
    if (mounted) setState(() => busy = false);
  }

  @override
  Widget build(BuildContext c) {
    final s = ref.watch(sessionProvider);
    final e = s.cache[widget.path];
    if (busy || failed || e == null) {
      return Scaffold(
        appBar: AppBar(),
        body: busy
            ? const Center(child: CircularProgressIndicator())
            : empty('Unable to open this collection.', retry: load),
      );
    }
    final songs = order == null ? s.songs(e) : s.resolve(Kind.song, order!),
        artist = e.kind == Kind.artist,
        album = e.kind == Kind.album;
    final albums = s.cache.values
        .where((a) => a.kind == Kind.album && a.artist == e.id)
        .toList();
    final selected = artist ? s.followed : s.saved;
    final saved = selected.contains(e.id);
    final length = songs.fold<int>(0, (n, e) => n + e.duration);
    return Scaffold(
      bottomNavigationBar: const SafeArea(child: MiniPlayer()),
      appBar: AppBar(
        actions: [
          if (e.mine)
            action('Manage playlist', Icons.more_vert, () => manage(c, s, e)),
        ],
      ),
      body: ListView.builder(
        itemCount: songs.length + 2,
        itemBuilder: (context, index) {
          if (index == 0) {
            return Column(
              children: [
                Art(
                  e.art,
                  size: (MediaQuery.sizeOf(c).width * .62).clamp(160.0, 320.0),
                  circle: artist,
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 20, 20, 6),
                  child: Text(
                    e.title,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 26,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                if (e.description.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 8,
                    ),
                    child: Text(
                      e.description,
                      style: const TextStyle(color: muted),
                      textAlign: TextAlign.center,
                    ),
                  ),
                if (!artist)
                  TextButton(
                    onPressed: album
                        ? () => c.push('/item/artist/${e.artist}')
                        : null,
                    child: label(
                      [
                        e.subtitle,
                        if (e.date.length >= 4) e.date.substring(0, 4),
                        '${songs.length} tracks',
                        clock(length),
                      ].join('  ·  '),
                      size: 13,
                      color: muted,
                    ),
                  ),
                Wrap(
                  spacing: 8,
                  alignment: WrapAlignment.center,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    if (e.mine)
                      OutlinedButton.icon(
                        onPressed: () => c.push('/browse?mix=${e.id}'),
                        icon: const Icon(Icons.add),
                        label: const Text('Add songs'),
                      ),
                    if (artist || album)
                      OutlinedButton(
                        onPressed: () => s.toggle(selected, e.id),
                        child: Text(
                          artist
                              ? (saved ? 'Following' : 'Follow')
                              : (saved ? 'Saved' : 'Save'),
                        ),
                      ),
                    if (songs.isNotEmpty) ...[
                      action(
                        'Shuffle all',
                        Icons.shuffle,
                        () => s.transport?.start(songs, 0, shuffle: true),
                      ),
                      FilledButton.icon(
                        onPressed: () => s.transport?.start(songs, 0),
                        icon: const Icon(Icons.play_arrow),
                        label: const Text('Play all'),
                      ),
                    ],
                  ],
                ),
                if (songs.isEmpty)
                  empty('No tracks yet.')
                else
                  heading(artist ? 'Popular songs' : 'Tracks'),
              ],
            );
          }
          if (index <= songs.length) {
            return MusicTile(
              songs[index - 1],
              group: songs,
              trailing: e.mine
                  ? action(
                      'Remove from playlist',
                      Icons.remove_circle_outline,
                      () => s.edit(
                        old: e,
                        ids: [...e.tracks]..remove(songs[index - 1].id),
                      ),
                    )
                  : null,
            );
          }
          if (!artist) return const SizedBox(height: 24);
          return Column(
            children: [
              Shelf(
                'Albums',
                albums.where((a) => s.songs(a).length > 1).toList(),
              ),
              Shelf(
                'Singles',
                albums.where((a) => s.songs(a).length == 1).toList(),
              ),
              Shelf(
                'Related artists',
                s.home
                    .where((a) => a.kind == Kind.artist && a.id != e.id)
                    .toList(),
              ),
            ],
          );
        },
      ),
    );
  }
}
