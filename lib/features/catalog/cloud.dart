import 'domain/catalog.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class CloudCatalog implements Catalog {
  final SupabaseClient client;
  CloudCatalog(this.client);
  static String table(Kind kind) => '${kind.name}s';
  static String fields(Kind kind) => switch (kind) {
    Kind.playlist => '*,playlist_songs(song_id,position)',
    Kind.artist => '*',
    _ => '*,artists(name)',
  };
  Entry parse(Kind k, Json j) {
    final list = List<Json>.from(j['playlist_songs'] ?? [])
      ..sort((a, b) => (a['position'] as int).compareTo(b['position']));
    final art = j['artwork_url'] ?? j['image_url'] ?? '';
    final mine =
        j['user_id'] != null && j['user_id'] == client.auth.currentUser?.id;
    return Entry(
      k,
      j['id'],
      j['title'] ?? j['name'],
      art is String && art.startsWith('https://') ? art : '',
      subtitle:
          j['artists']?['name'] ??
          (k == Kind.playlist
              ? (mine
                    ? 'You'
                    : j['user_id'] == null
                    ? 'Pulse Editors'
                    : 'Community')
              : ''),
      artist: j['artist_id'] ?? '',
      album: j['album_id'] ?? '',
      genre: j['genre'] ?? '',
      date: j['release_date'] ?? '',
      description: j['description'] ?? j['biography'] ?? '',
      duration: j['duration'] ?? 0,
      audio: j['audio_url'] ?? '',
      low: j['low_url'] ?? '',
      mine: mine,
      downloadable: j['downloadable'] == true,
      tracks: list.map((r) => r['song_id'] as String).toList(),
      lyrics: {
        for (final line in (j['lyrics'] as Map? ?? {}).entries)
          if (int.tryParse(line.key) != null && line.value is String)
            int.parse(line.key): line.value,
      },
    );
  }

  Future<List<Entry>> fetch(
    Kind k, {
    String q = '',
    int offset = 0,
    int size = 30,
    String? key,
    String? value,
    List<String>? ids,
  }) async {
    var request = client.from(table(k)).select(fields(k));
    if (ids != null) request = request.inFilter('id', ids);
    if (key != null) request = request.eq(key, value!);
    if (k == Kind.playlist && key == null && ids == null) {
      request = request.eq('is_public', true);
    }
    if (q.isNotEmpty) {
      request = request.ilike(k == Kind.artist ? 'name' : 'title', '%$q%');
    }
    final sort = k == Kind.song
        ? (key == 'album_id' ? 'track_number' : 'popularity')
        : k == Kind.album
        ? 'release_date'
        : 'created_at';
    final rows = await request
        .order(sort, ascending: sort == 'track_number')
        .order('id')
        .range(offset, offset + size - 1);
    return rows.map((j) => parse(k, j)).toList();
  }

  @override
  Future<List<Entry>> page(String query, int offset) async {
    final groups = await Future.wait([
      for (final k in Kind.values) fetch(k, q: query, offset: offset),
      if (query.isNotEmpty)
        fetch(Kind.song, key: 'genre', value: query, offset: offset),
    ]);
    return {
      for (final e in groups.expand((g) => g)) e.route: e,
    }.values.toList();
  }

  @override
  Future<List<Entry>> lookup(Kind kind, List<String> ids) async {
    final items = <Entry>[];
    for (int i = 0; i < ids.length; i += 50) {
      items.addAll(
        await fetch(kind, ids: ids.skip(i).take(50).toList(), size: 50),
      );
    }
    return items;
  }

  @override
  Future<List<Entry>> details(Entry e) async {
    if (e.kind == Kind.playlist) return lookup(Kind.song, e.tracks);
    return [
      ...await fetch(
        Kind.song,
        key: e.kind == Kind.artist ? 'artist_id' : 'album_id',
        value: e.id,
        size: 500,
      ),
      if (e.kind == Kind.artist)
        ...await fetch(Kind.album, key: 'artist_id', value: e.id, size: 100),
    ];
  }
}

class AccountRepository {
  final SupabaseClient client;
  final String uid;
  AccountRepository(this.client, this.uid);
  void guard() {
    if (client.auth.currentUser?.id != uid) throw StateError('Session expired');
  }

  Future<List<String>> ids(
    String table,
    String key, {
    String date = 'created_at',
  }) async {
    guard();
    final rows = await client
        .from(table)
        .select(key)
        .eq('user_id', uid)
        .order(date, ascending: false)
        .limit(table == 'listening_history' ? 50 : 1000);
    return rows.map((r) => r[key] as String).toSet().toList();
  }

  Future<Json> load(CloudCatalog catalog) async {
    guard();
    final profile = await client
        .from('profiles')
        .select()
        .eq('id', uid)
        .single();
    final settings = await client
        .from('user_settings')
        .select()
        .eq('user_id', uid)
        .maybeSingle();
    final lists = await catalog.fetch(
      Kind.playlist,
      key: 'user_id',
      value: uid,
      size: 1000,
    );
    return {
      ...?settings?['settings_json'] as Json?,
      'name': profile['username'],
      'avatar': profile['avatar_url'] ?? '',
      'mixes': lists.map((e) => e.toJson()).toList(),
      'likes': await ids('liked_songs', 'song_id'),
      'saved': await ids('saved_albums', 'album_id'),
      'follows': await ids('followed_artists', 'artist_id'),
      'recent': await ids('listening_history', 'song_id', date: 'played_at'),
    };
  }

  Future<void> mark(String table, String key, String id, bool add) async {
    guard();
    final data = {'user_id': uid, key: id};
    if (add) {
      await client.from(table).insert(data);
    } else {
      await client.from(table).delete().match(data);
    }
  }

  Future<void> saveMix(Entry e, bool remove) async {
    guard();
    if (remove) {
      await client.from('playlists').delete().eq('id', e.id).eq('user_id', uid);
      return;
    }
    await client.rpc(
      'save_mix',
      params: {
        'mix': e.id,
        'name': e.title,
        'about': e.description,
        'cover': e.art,
        'tracks': e.tracks,
      },
    );
  }

  Future<void> settings(Json settings) async {
    guard();
    await client.from('user_settings').upsert({
      'user_id': uid,
      'settings_json': settings,
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    }, onConflict: 'user_id');
  }

  Future<void> updateProfile(String name, String avatar) async {
    guard();
    await client
        .from('profiles')
        .update({'username': name, 'avatar_url': avatar})
        .eq('id', uid);
  }
}
