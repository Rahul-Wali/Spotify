// Generates SQL only. Upload the bundled files to your authorized project first.
import 'dart:io';
import 'package:pulse_music/features/catalog/domain/catalog.dart';

void main(List<String> args) {
  final url = Uri.tryParse(args.firstOrNull ?? '');
  if (url == null ||
      url.scheme != 'https' ||
      url.host.isEmpty ||
      url.path.isNotEmpty) {
    stderr.writeln(
      'Supply the project origin, e.g. https://PROJECT.supabase.co',
    );
    exitCode = 64;
    return;
  }
  String quote(String text) => "'${text.replaceAll("'", "''")}'";
  String id(String value) {
    final type = {'a': 1, 'b': 2, 's': 4, 'p': 5}[value[0]];
    final n = int.parse(value.substring(1)) + 1;
    return quote(
      '${type}0000000-0000-4000-8000-${n.toString().padLeft(12, '0')}',
    );
  }

  String object(String path) => quote(
    '${url.origin}/storage/v1/object/public/${path.endsWith('.jpg') ? 'pulse-art' : 'pulse-media'}/demo/${path.split('/').last}',
  );
  final entries = DemoCatalog.entries;
  stdout.writeln('begin;');
  for (final kind in [Kind.artist, Kind.album, Kind.song, Kind.playlist]) {
    int index = 0;
    for (final e in entries.where((e) => e.kind == kind)) {
      final key = id(kind == Kind.playlist ? 'p${index++}' : e.id);
      final name = quote(e.title), art = object(e.art);
      switch (kind) {
        case Kind.artist:
          stdout.writeln(
            'insert into public.artists(id,name,image_url,biography) values($key,$name,$art,${quote(e.description)}) on conflict(id) do update set image_url=excluded.image_url;',
          );
        case Kind.album:
          stdout.writeln(
            'insert into public.albums(id,title,artwork_url,artist_id,release_date) values($key,$name,$art,${id(e.artist)},${quote(e.date)}) on conflict(id) do update set artwork_url=excluded.artwork_url;',
          );
        case Kind.song:
          stdout.writeln(
            'insert into public.songs(id,title,artwork_url,artist_id,album_id,duration,audio_url,genre,release_date,is_active,downloadable) values($key,$name,$art,${id(e.artist)},${id(e.album)},${e.duration},${object(e.audio)},${quote(e.genre)},${quote(e.date)},true,true) on conflict(id) do nothing;',
          );
        case Kind.playlist:
          stdout.writeln(
            'insert into public.playlists(id,title,artwork_url,description,is_public) values($key,$name,$art,${quote(e.description)},true) on conflict(id) do nothing;',
          );
          for (final (i, song) in e.tracks.indexed) {
            stdout.writeln(
              'insert into public.playlist_songs(playlist_id,song_id,position) values($key,${id(song)},$i) on conflict(playlist_id,song_id) do nothing;',
            );
          }
      }
    }
  }
  stdout.writeln('commit;');
}
