import 'dart:io';
import 'dart:ui' show PlatformDispatcher;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:path_provider/path_provider.dart';

import 'youtube.dart';

/// Personal device credential, separate from account data and shareable builds.
class DiscoveryAccess {
  static const _storage = FlutterSecureStorage();
  static const _name = 'pulse.discovery.youtube';
  static final valid = RegExp(r'^AIza[0-9A-Za-z_-]{35}$');
  static String? _key;
  static Future<void> initialize() async {
    try {
      _key = await _storage.read(key: _name);
      // ADB may stage a one-time import in Android's scoped app directory.
      final dir = await getExternalStorageDirectory();
      if (dir == null) return;
      final file = File('${dir.path}/pulse-youtube.import');
      if (!await file.exists()) return;
      try {
        if (await file.length() <= 64) {
          final value = (await file.readAsString()).trim();
          if (valid.hasMatch(value)) {
            await configure(value);
            await File('${dir.path}/pulse-youtube.ready').writeAsString('ok');
          }
        }
      } finally {
        await file.delete();
      }
    } catch (_) {
      // Keystore or disk failures must not prevent local listening.
    }
  }

  static Future<void> configure(String? value) async {
    if (value == null) {
      await _storage.delete(key: _name);
    } else {
      if (!valid.hasMatch(value)) throw const FormatException();
      await _storage.write(key: _name, value: value);
      if (await _storage.read(key: _name) != value) {
        throw StateError('Storage failure');
      }
    }
    _key = value;
  }
}

final discoveryProvider = Provider<YouTubeCatalog?>((ref) {
  final value = DiscoveryAccess._key;
  if (value == null) return null;
  final region = PlatformDispatcher.instance.locale.countryCode;
  final catalog = YouTubeCatalog(
    value,
    region != null && region.length == 2 ? region : 'IN',
  );
  ref.onDispose(catalog.dispose);
  return catalog;
});
