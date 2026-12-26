import 'dart:convert';
import 'dart:io';

import 'package:uuid/uuid.dart';

import '../features/catalog/cloud.dart';

import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../features/catalog/domain/catalog.dart';

abstract interface class Transport {
  void start(List<Entry> entries, int index, {bool shuffle = false});
  void toggle();
  Future<void> pause();
  void next();
  void previous();
  void seek(Duration position);
  void mix();
  void repeat();
  void append(Entry song);
  void remove(int index);
  void move(int from, int to);
  List<Entry> get tracks;
  int get current;
  bool get playing;
  bool get shuffled;
  String get output;
  int get loop;
  Stream<Duration> get position;
}

final sessionProvider = ChangeNotifierProvider<Session>(
  (ref) => Session(DemoCatalog())..init(),
);

class Session extends ChangeNotifier {
  Session(this.catalog, {this.prefs, this.scope = 'guest', this.account}) {
    final raw = prefs?.getString('library-$scope');
    if (raw != null) {
      try {
        final data = jsonDecode(raw);
        restore(data);
        plays.addAll(Map<String, int>.from(data['plays'] ?? {}));
        offline.addAll(Map<String, String>.from(data['offline'] ?? {}));
        offline.removeWhere((_, path) => !File(path).existsSync());
        remember((data['cache'] as List).map((j) => Entry.fromJson(j)));
      } catch (_) {
        error = 'Could not restore library.';
      }
    }
  }
  final AccountRepository? account;
  Future<void> Function()? logout;
  bool autoplay = true, alerts = true;
  String avatar = '';
  Json get preferences => {
    'quality': quality,
    'autoplay': autoplay,
    'alerts': alerts,
    'history': history,
  };
  void restore(Json j) {
    username = j['name'] ?? 'Guest';
    avatar = j['avatar'] ?? '';
    quality = j['quality'] == 'Data saver' ? 'Data saver' : 'Standard';
    autoplay = j['autoplay'] ?? true;
    alerts = j['alerts'] ?? true;
    void fill(List<String> target, String key) {
      target
        ..clear()
        ..addAll(List<String>.from(j[key] ?? []));
    }

    fill(liked, 'likes');
    fill(saved, 'saved');
    fill(followed, 'follows');
    fill(history, 'history');
    fill(recent, 'recent');
    playlists
      ..clear()
      ..addAll((j['mixes'] as List? ?? []).map((e) => Entry.fromJson(e)));
    remember(playlists);
  }

  bool closed = false;
  @override
  void dispose() {
    closed = true;
    super.dispose();
  }

  Future<void> writes = Future.value();
  void persist([Future<void> Function(AccountRepository)? remote]) {
    final used = {
      ...liked,
      ...recent,
      ...mostPlayed,
      ...saved,
      ...followed,
      ...offline.keys,
      for (final m in playlists) ...m.tracks,
    };
    prefs?.setString(
      'library-$scope',
      jsonEncode({
        ...preferences,
        'name': username,
        'avatar': avatar,
        'mixes': playlists.map((e) => e.toJson()).toList(),
        'likes': liked,
        'recent': recent,
        'plays': plays,
        'saved': saved,
        'follows': followed,
        'offline': offline,
        'cache': cache.values
            .where((e) => used.contains(e.id))
            .map((e) => e.toJson())
            .toList(),
      }),
    );
    changed();
    final repo = account;
    if (repo != null && remote != null) {
      writes = writes.then((_) => remote(repo)).catchError((Object _) {
        message('Could not sync. This change is only saved locally.');
      });
    }
  }

  void updateSettings() {
    final data = {
      ...preferences,
      'history': [...history],
    };
    persist((repo) => repo.settings(data));
  }

  void updateProfile(String name, String image) {
    username = name;
    avatar = image;
    persist((repo) => repo.updateProfile(name, image));
  }

  Entry edit({
    Entry? old,
    String? name,
    String? description,
    String? cover,
    List<String>? ids,
  }) {
    final tracks = ids ?? old?.tracks ?? [];
    final entry = Entry(
      Kind.playlist,
      old?.id ?? const Uuid().v4(),
      name ?? old!.title,
      cover ?? old?.art ?? '',
      subtitle: 'You',
      description: description ?? old?.description ?? '',
      mine: true,
      tracks: List.unmodifiable(tracks),
    );
    playlists.removeWhere((m) => m.id == entry.id);
    playlists.insert(0, entry);
    remember([entry]);
    persist((repo) => repo.saveMix(entry, false));
    return entry;
  }

  void removeMix(Entry e) {
    playlists.removeWhere((m) => m.id == e.id);
    cache.remove(e.route);
    persist((repo) => repo.saveMix(e, true));
  }

  void add(Entry mix, Entry song) {
    if (mix.tracks.contains(song.id)) {
      message('Already in this playlist.');
      return;
    }
    edit(old: mix, ids: [...mix.tracks, song.id]);
    message('Added to ${mix.title}');
  }

  final SharedPreferences? prefs;
  final String scope;
  String quality = 'Standard';
  final messenger = GlobalKey<ScaffoldMessengerState>();
  void message(String text) =>
      messenger.currentState?.showSnackBar(SnackBar(content: Text(text)));
  final plays = <String, int>{};
  List<String> get mostPlayed {
    final ids = plays.keys.toList()
      ..sort((a, b) => plays[b]!.compareTo(plays[a]!));
    return ids.take(12).toList();
  }

  void played(Entry e) {
    plays.update(e.id, (n) => n + 1, ifAbsent: () => 1);
    record(recent, e.id);
  }

  final Catalog catalog;
  final Map<String, Entry> cache = {};
  List<Entry> home = [];
  final List<Entry> playlists = [];
  final List<String> liked = [],
      saved = [],
      followed = [],
      history = [],
      recent = [];
  final Map<String, double> pending = {};
  final Map<String, String> offline = {};
  String username = 'Guest';
  String? error;
  bool loading = true;
  Transport? transport;
  Entry? get now {
    final t = transport;
    return t == null || t.current < 0 || t.current >= t.tracks.length
        ? null
        : t.tracks[t.current];
  }

  void changed() {
    if (!closed) notifyListeners();
  }

  void remember(Iterable<Entry> items) {
    for (final e in items) {
      cache[e.route] = e;
    }
  }

  List<Entry> resolve(Kind k, List<String> ids) =>
      ids.map((id) => cache['/item/${k.name}/$id']).whereType<Entry>().toList();
  List<Entry> songs(Entry e) => e.kind == Kind.playlist
      ? resolve(Kind.song, e.tracks)
      : cache.values
            .where(
              (s) =>
                  s.kind == Kind.song &&
                  (e.kind == Kind.album ? s.album == e.id : s.artist == e.id),
            )
            .toList();
  Future<void> init() async {
    loading = true;
    error = null;
    changed();
    try {
      home = await catalog.page('', 0);
      remember(home);
      if (account == null && catalog is CloudCatalog) {
        remember(
          await catalog.lookup(
            Kind.song,
            {
              ...liked,
              ...recent,
              for (final e in playlists) ...e.tracks,
            }.toList(),
          ),
        );
        remember(await catalog.lookup(Kind.album, saved));
        remember(await catalog.lookup(Kind.artist, followed));
      }
      if (account != null) {
        restore(await account!.load(catalog as CloudCatalog));
        remember(
          await catalog.lookup(
            Kind.song,
            {
              ...liked,
              ...recent,
              for (final e in playlists) ...e.tracks,
            }.toList(),
          ),
        );
        remember(await catalog.lookup(Kind.album, saved));
        remember(await catalog.lookup(Kind.artist, followed));
        persist();
      }
    } catch (_) {
      error = 'Could not load music. Check your connection.';
    }
    loading = false;
    changed();
  }

  Future<List<Entry>> search(String q, int offset) async {
    final result = await catalog.page(q, offset);
    remember(result);
    return [
      if (offset == 0)
        ...playlists.where(
          (p) => p.title.toLowerCase().contains(q.toLowerCase()),
        ),
      ...result,
    ];
  }

  void toggle(List<String> list, String id) {
    if (!list.remove(id)) list.insert(0, id);
    final (table, key) = identical(list, liked)
        ? ('liked_songs', 'song_id')
        : identical(list, saved)
        ? ('saved_albums', 'album_id')
        : ('followed_artists', 'artist_id');
    final selected = list.contains(id);
    persist((repo) => repo.mark(table, key, id, selected));
  }

  void record(List<String> list, String id) {
    list.remove(id);
    list.insert(0, id);
    if (list.length > 50) list.removeLast();
    if (identical(list, history)) {
      updateSettings();
    } else {
      persist((repo) => repo.mark('listening_history', 'song_id', id, true));
    }
  }
}
