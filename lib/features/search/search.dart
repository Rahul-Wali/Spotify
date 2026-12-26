import '../discovery/access.dart';
import '../discovery/discovery.dart';
import '../discovery/youtube.dart';

import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../shared/session.dart';
import '../../shared/widgets.dart';
import '../home/home.dart';
import '../catalog/domain/catalog.dart';

class SearchScreen extends ConsumerStatefulWidget {
  final String initial;
  final String? mixId;
  const SearchScreen({this.initial = '', this.mixId, super.key});
  @override
  ConsumerState<SearchScreen> createState() => _SearchState();
}

class _SearchState extends ConsumerState<SearchScreen> {
  late final input = TextEditingController(text: widget.initial);
  Timer? timer;
  int source = 0;
  int generation = 0, offset = 0;
  bool loading = false, failed = false, more = false;
  List<Entry> results = [];
  @override
  void initState() {
    super.initState();
    if (widget.initial.isNotEmpty) {
      source = 2;
      request(widget.initial);
    }
  }

  @override
  void dispose() {
    timer?.cancel();
    input.dispose();
    super.dispose();
  }

  void request(String value) {
    timer?.cancel();
    final q = value.trim();
    final id = ++generation;
    final local =
        q.isNotEmpty &&
        !movieQuery(q) &&
        q.length <= 120 &&
        (source != 1 || ref.read(discoveryProvider) == null);
    setState(() {
      results = [];
      offset = 0;
      more = false;
      failed = false;
      loading = local;
    });
    if (local) {
      timer = Timer(const Duration(milliseconds: 320), () => load(q, id));
    }
  }

  Future<void> load(String q, int id) async {
    setState(() {
      loading = true;
      failed = false;
    });
    try {
      final data = await ref.read(sessionProvider).search(q, offset);
      if (mounted && id == generation) {
        setState(() {
          results.addAll(data);
          more = data.length >= 30;
          offset += 30;
        });
      }
    } catch (_) {
      if (mounted && id == generation) setState(() => failed = true);
    } finally {
      if (mounted && id == generation) setState(() => loading = false);
    }
  }

  void select(String q) {
    input.text = q;
    request(q);
  }

  @override
  Widget build(BuildContext c) {
    final s = ref.watch(sessionProvider);
    final q = input.text.trim();
    final online = ref.watch(discoveryProvider);
    final blocked = movieQuery(q);
    final youtube = online != null && source != 2;
    final mix = s.playlists.where((m) => m.id == widget.mixId).firstOrNull;
    Widget addTrack(Entry e) {
      final added = mix!.tracks.contains(e.id);
      void update() {
        if (added) {
          s.edit(old: mix, ids: [...mix.tracks]..remove(e.id));
        } else {
          s.add(mix, e);
        }
      }

      return MusicTile(
        e,
        tap: update,
        trailing: action(
          added ? 'Remove from playlist' : 'Add to playlist',
          added ? Icons.check_circle : Icons.add_circle_outline,
          update,
        ),
      );
    }

    void record() {
      if (!blocked && q.isNotEmpty && q.length <= 120) s.record(s.history, q);
    }

    return Scaffold(
      appBar: AppBar(
        title: label(mix == null ? 'Search' : 'Add to ${mix.title}', size: 23),
      ),
      body: SafeArea(
        child: ListView(
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: TextField(
                controller: input,
                onChanged: request,
                onSubmitted: (_) => record(),
                textInputAction: TextInputAction.search,
                decoration: InputDecoration(
                  prefixIcon: const Icon(Icons.search),
                  hintText: source == 1 && youtube
                      ? 'Search podcasts…'
                      : 'Songs, artists, albums…',
                  suffixIcon: q.isEmpty
                      ? null
                      : action('Clear', Icons.close, () => select('')),
                ),
              ),
            ),
            if (online != null && mix == null)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Wrap(
                  spacing: 8,
                  children: [
                    for (final (i, text) in [
                      'Songs',
                      'Podcasts',
                      'Pulse only',
                    ].indexed)
                      ChoiceChip(
                        label: Text(text),
                        showCheckmark: false,
                        selected: source == i,
                        onSelected: (_) {
                          source = i;
                          request(input.text);
                        },
                      ),
                  ],
                ),
              ),
            if (blocked || q.length > 120)
              empty(
                blocked
                    ? 'Movies and trailers are unavailable. Search for a song, artist or podcast.'
                    : 'Use a shorter search.',
              )
            else if (mix != null) ...[
              if (loading) const LinearProgressIndicator(),
              if (failed)
                empty('Search failed.', retry: () => load(q, generation)),
              if (q.isEmpty) heading('Suggested songs'),
              if (q.isNotEmpty &&
                  !loading &&
                  !failed &&
                  !results.any((e) => e.kind == Kind.song))
                empty('No songs found.'),
              for (final e in (q.isEmpty ? s.home : results).where(
                (e) => e.kind == Kind.song,
              ))
                addTrack(e),
              if (more && !loading && !failed)
                TextButton(
                  onPressed: () => load(q, generation),
                  child: const Text('Load more'),
                ),
            ] else if (q.isEmpty) ...[
              if (s.history.isNotEmpty) ...[
                heading(
                  'Recent searches',
                  action: TextButton(
                    onPressed: () {
                      s.history.clear();
                      online?.clear();
                      s.updateSettings();
                    },
                    child: const Text('Clear history'),
                  ),
                ),
                for (final term in s.history.take(6))
                  ListTile(
                    leading: const Icon(Icons.history),
                    title: label(term),
                    onTap: () => select(term),
                  ),
              ],
              if (youtube)
                const Padding(
                  padding: EdgeInsets.fromLTRB(20, 16, 20, 0),
                  child: Text(
                    'Online searches use YouTube. Play right here in Pulse.',
                  ),
                ),
              if (youtube && source == 1)
                const DiscoveryCharts(initial: Feed.podcasts),
              if (!(youtube && source == 1)) ...[
                heading('Browse categories'),
                Categories(s.home),
                Shelf(
                  'Suggested artists',
                  s.home.where((e) => e.kind == Kind.artist).toList(),
                ),
              ],
            ] else ...[
              if (youtube && q.length >= 2) ...[
                heading(source == 1 ? 'YouTube podcasts' : 'YouTube songs'),
                const Padding(
                  padding: EdgeInsets.fromLTRB(20, 0, 16, 8),
                  child: Text(
                    'Play here · Keep the player visible',
                    style: TextStyle(fontSize: 13),
                  ),
                ),
                OnlineList(
                  online,
                  source == 1 ? Feed.podcasts : Feed.songs,
                  q,
                  record: record,
                ),
              ] else if (youtube && q.length < 2)
                empty('Enter at least two characters.'),
              if (loading) const LinearProgressIndicator(),
              if (failed)
                empty(
                  'Search failed. Check your connection.',
                  retry: () => load(q, generation),
                ),
              if (!youtube && !failed && !loading && results.isEmpty)
                empty('No results for “$q”. Try a shorter name.'),
              for (final kind in Kind.values)
                if (results.any((e) => e.kind == kind)) ...[
                  heading(
                    [
                      youtube ? 'Play in Pulse' : 'Songs',
                      'Albums',
                      'Artists',
                      'Playlists',
                    ][kind.index],
                  ),
                  for (final e in results.where((e) => e.kind == kind))
                    MusicTile(
                      e,
                      tap: () {
                        record();
                        openEntry(c, s, e, results);
                      },
                    ),
                ],
              if (more && !loading && !failed)
                TextButton(
                  onPressed: () => load(q, generation),
                  child: const Text('Load more'),
                ),
            ],
          ],
        ),
      ),
    );
  }
}
