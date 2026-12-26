typedef Json = Map<String, dynamic>;

/// One stable resource identity across discovery, playback and library views.
enum Kind { song, album, artist, playlist }

class Entry {
  final Kind kind;
  final String id,
      title,
      art,
      subtitle,
      description,
      artist,
      album,
      genre,
      date,
      audio,
      low;
  final int duration;
  final bool downloadable, mine;
  final List<String> tracks;
  final Map<int, String> lyrics;
  const Entry(
    this.kind,
    this.id,
    this.title,
    this.art, {
    this.subtitle = '',
    this.description = '',
    this.artist = '',
    this.album = '',
    this.genre = '',
    this.date = '',
    this.audio = '',
    this.low = '',
    this.duration = 0,
    this.downloadable = false,
    this.mine = false,
    this.tracks = const [],
    this.lyrics = const {},
  });
  String get route => '/item/${kind.name}/$id';
  String get label => subtitle.isEmpty ? kind.name : subtitle;
  Json toJson() => {
    'kind': kind.name,
    'id': id,
    'title': title,
    'art': art,
    'subtitle': subtitle,
    'description': description,
    'artist': artist,
    'album': album,
    'genre': genre,
    'date': date,
    'audio': audio,
    'low': low,
    'duration': duration,
    'downloadable': downloadable,
    'mine': mine,
    'tracks': tracks,
    'lyrics': lyrics.map((k, v) => MapEntry('$k', v)),
  };
  factory Entry.fromJson(Json j) => Entry(
    Kind.values.byName(j['kind']),
    j['id'],
    j['title'],
    j['art'],
    subtitle: j['subtitle'],
    description: j['description'],
    artist: j['artist'],
    album: j['album'],
    genre: j['genre'],
    date: j['date'],
    audio: j['audio'],
    low: j['low'],
    duration: j['duration'],
    downloadable: j['downloadable'],
    mine: j['mine'],
    tracks: List<String>.from(j['tracks']),
    lyrics: (j['lyrics'] as Map).map(
      (k, v) => MapEntry(int.parse(k), v as String),
    ),
  );
}

abstract interface class Catalog {
  Future<List<Entry>> page(String query, int offset);
  Future<List<Entry>> details(Entry entry);
  Future<List<Entry>> lookup(Kind kind, List<String> ids);
}

class DemoCatalog implements Catalog {
  static const names = ['Mira Sol', 'Ellis Vale', 'Jun Kato'];
  static const bios = [
    'A producer weaving shimmering synth lines into late-night club rhythms.',
    'Warm keys and restless percussion meet in Ellis’s tiny home studio.',
    'A composer tracing quiet landscapes in piano and electronics.',
  ];
  static const titles = [
    'Solar Flare',
    'Velvet Hour',
    'Day Trip',
    'Still House',
    'Tail Lights',
    'Clementine',
  ];
  static const albums = [
    'Event Horizon',
    'Soft Focus',
    'In Orbit',
    'Evergreen',
    'On the Run',
    'Golden Days',
  ];
  static const genres = [
    'House',
    'Disco',
    'Jazz hop',
    'Ambient',
    'Garage',
    'Chill',
  ];
  static const owners = [0, 1, 1, 2, 0, 2];
  static String image(int i) => 'assets/images/$i.jpg';
  static final entries = <Entry>[
    for (int i = 0; i < 6; i++)
      Entry(
        Kind.song,
        's$i',
        titles[i],
        image(i),
        subtitle: names[owners[i]],
        artist: 'a${owners[i]}',
        album: 'b$i',
        genre: genres[i],
        date: '2026-0${i + 1}-01',
        duration: 20,
        audio: 'assets/demo_audio/$i.mp3',
        downloadable: true,
      ),
    for (int i = 0; i < 3; i++)
      Entry(Kind.artist, 'a$i', names[i], image(i + 6), description: bios[i]),
    for (int i = 0; i < 6; i++)
      Entry(
        Kind.album,
        'b$i',
        albums[i],
        image(i),
        subtitle: names[owners[i]],
        artist: 'a${owners[i]}',
        date: '2026-0${i + 1}-01',
      ),
    Entry(
      Kind.playlist,
      'night',
      'After Hours',
      image(4),
      subtitle: 'Pulse Editors',
      description: 'Neon streets, deep bass and the long way home.',
      tracks: ['s4', 's0', 's1'],
    ),
    Entry(
      Kind.playlist,
      'calm',
      'Slow Mornings',
      image(5),
      subtitle: 'Pulse Editors',
      description: 'A little room to breathe.',
      tracks: ['s5', 's3', 's2'],
    ),
    Entry(
      Kind.playlist,
      'orbit',
      'Fresh Frequencies',
      image(2),
      subtitle: 'Pulse Editors',
      description: 'Six new sounds from our studio.',
      tracks: ['s2', 's1', 's0', 's3', 's4', 's5'],
    ),
  ];
  @override
  Future<List<Entry>> page(String query, int offset) async => entries
      .where(
        (e) => '${e.title} ${e.subtitle} ${e.genre}'.toLowerCase().contains(
          query.toLowerCase(),
        ),
      )
      .skip(offset)
      .take(30)
      .toList();
  @override
  Future<List<Entry>> details(Entry entry) async => entries;
  @override
  Future<List<Entry>> lookup(Kind kind, List<String> ids) async =>
      entries.where((e) => e.kind == kind && ids.contains(e.id)).toList();
}

String clock(int seconds) =>
    '${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}';
