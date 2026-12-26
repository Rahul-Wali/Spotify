import 'dart:io';
import 'package:flutter/services.dart';
import 'package:disk_space_plus/disk_space_plus.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:uuid/uuid.dart';
import '../../shared/session.dart';
import '../catalog/domain/catalog.dart';

/// Catalog opt-in is only appropriate for media licensed for permanent copies.
Future<void> download(Session s, Entry song) async {
  final id = song.id;
  if (s.pending.containsKey(id)) return;
  final existing = s.offline[id];
  if (existing != null) {
    try {
      final file = File(existing);
      if (await file.exists()) await file.delete();
      s.offline.remove(id);
      s.persist();
    } catch (_) {
      s.message('Unable to remove download.');
    }
    return;
  }
  if (!song.downloadable) return;
  s.pending[id] = 0;
  s.changed();
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 15);
  File? partial;
  try {
    final folder = await getApplicationSupportDirectory();
    final space = await DiskSpacePlus().getFreeDiskSpaceForPath(folder.path);
    if (space == null || space < 10) throw const FileSystemException();
    final target = '${folder.path}/${const Uuid().v4()}.mp3';
    partial = File('$target.part');
    if (song.audio.startsWith('assets/demo_audio/')) {
      await partial.writeAsBytes(
        (await rootBundle.load(song.audio)).buffer.asUint8List(),
      );
    } else {
      final uri = Uri.parse(song.audio);
      if (uri.scheme != 'https') throw const FormatException();
      final request = await client.getUrl(uri);
      request.followRedirects = false;
      final response = await request.close().timeout(
        const Duration(seconds: 20),
      );
      final size = response.contentLength;
      if (response.statusCode != 200 ||
          size < 1 ||
          size > 52428800 ||
          size > (space - 5) * 1048576 ||
          response.headers.contentType?.mimeType != 'audio/mpeg') {
        throw const FormatException();
      }
      final sink = partial.openWrite();
      int total = 0;
      try {
        await for (final chunk in response.timeout(
          const Duration(seconds: 20),
        )) {
          total += chunk.length;
          if (total > size || s.closed) throw const FormatException();
          sink.add(chunk);
          if (total / size - s.pending[id]! > .02) {
            s.pending[id] = total / size;
            s.changed();
          }
        }
        if (total != size) throw const FormatException();
      } finally {
        await sink.close();
      }
    }
    await partial.rename(target);
    partial = null;
    s.offline[id] = target;
    s.persist();
    if (s.alerts) s.message('Saved for offline listening.');
  } catch (_) {
    s.message('Download failed. Check storage and connection.');
  } finally {
    client.close(force: true);
    s.pending.remove(id);
    s.changed();
    if (partial != null && await partial.exists()) await partial.delete();
  }
}

Future<String?> pickArt(Session s) async {
  try {
    final picked = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      maxWidth: 900,
      maxHeight: 900,
      imageQuality: 85,
    );
    if (picked == null) return null;
    final file = File(picked.path);
    if (await file.length() > 5242880) throw const FormatException();
    final name = '${const Uuid().v4()}.${file.path.split('.').last}';
    final account = s.account;
    if (account != null) {
      account.guard();
      final bucket = account.client.storage.from('pulse-art');
      final path = '${account.uid}/$name';
      await bucket.upload(path, file);
      return bucket.getPublicUrl(path);
    }
    return (await file.copy(
      '${(await getApplicationSupportDirectory()).path}/$name',
    )).path;
  } catch (_) {
    s.message('Choose a JPG, PNG or WebP smaller than 5 MB.');
    return null;
  }
}
