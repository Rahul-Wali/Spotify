import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:http/http.dart' as http;

// Keep the Data API and the embedded player aligned with the Gradle ID.
const androidPackage = kDebugMode
    ? 'com.pulsemusic.app.fullscreenqa'
    : 'com.pulsemusic.app';

enum Feed { trending, songs, podcasts }

final _movie = RegExp(
  r'\b((?:official|new)?trailers?|teasers?|(?:full)?movies?|films?|cinema|web\s*series|full\s*episode|motion\s*picture|scenes?|sneak\s*peek)\b|ट्रेलर|टीज़र|फिल्म|फ़िल्म|मूवी|ट्रेलर|ट्रैलर|டிரெய்லர்|ట్రైలర్|ട്രെയിലർ|ಟ್ರೇಲರ್',
  caseSensitive: false,
);
bool movieQuery(String term) => _movie.hasMatch(term.replaceAll('_', ' '));
final _junk = RegExp(
  r'\b(shorts?|reactions?|prank|vlogs?|reviews?|news|tutorial|interview|explained|behind the scenes|making of|how to|karaoke tutorial)\b',
  caseSensitive: false,
);
final _podcast = RegExp(r'\bpodcasts?\b|पॉडकास्ट', caseSensitive: false);
final _id = RegExp(r'^[a-zA-Z0-9_-]{11}$');

class DiscoveryFailure implements Exception {
  final String message;
  const DiscoveryFailure(this.message);
}

/// YouTube metadata never becomes a playable or downloadable Pulse track.
class DiscoveryItem {
  final String id, title, channel;
  final int? views;
  final int seconds;
  const DiscoveryItem(
    this.id,
    this.title,
    this.channel,
    this.views,
    this.seconds,
  );
  static bool validId(String id) => _id.hasMatch(id);
  static DiscoveryItem? parse(Map<String, dynamic> row, Feed feed) {
    final snippet = row['snippet'];
    final id = row['id'];
    if (row['status']?['embeddable'] != true) return null;
    if (snippet is! Map || id is! String || !_id.hasMatch(id)) return null;
    final title = snippet['title'] as String? ?? '';
    final channel = snippet['channelTitle'] as String? ?? '';
    if (title.isEmpty ||
        channel.isEmpty ||
        movieQuery(title) ||
        (snippet['liveBroadcastContent'] ?? 'none') != 'none') {
      return null;
    }
    final match = RegExp(r'^PT(?:(\d+)H)?(?:(\d+)M)?(?:(\d+)S)?$')
        .firstMatch(row['contentDetails']?['duration'] ?? '');
    if (match == null) return null;
    int unit(int i) => int.tryParse(match[i] ?? '') ?? 0;
    final seconds = unit(1) * 3600 + unit(2) * 60 + unit(3);
    final podcast = _podcast.hasMatch('$title $channel');
    if (feed == Feed.podcasts) {
      if (!podcast ||
          seconds < 1200 ||
          snippet['categoryId'] == '1' ||
          RegExp(
            r'#shorts|highlights|\bclips?\b',
            caseSensitive: false,
          ).hasMatch(title)) {
        return null;
      }
    } else if (snippet['categoryId'] != '10' ||
        podcast ||
        seconds < 60 ||
        seconds > 900 ||
        _junk.hasMatch(title)) {
      return null;
    }
    return DiscoveryItem(
      id,
      title,
      channel,
      int.tryParse(row['statistics']?['viewCount'] ?? ''),
      seconds,
    );
  }
}

class YouTubeCatalog {
  final String _credential;
  final String region;
  final http.Client _http;
  final _cache = <(Feed, String), (DateTime, Future<List<DiscoveryItem>>)>{};
  YouTubeCatalog(this._credential, this.region, {http.Client? client})
    : _http = client ?? http.Client();
  void dispose() {
    _cache.clear();
    _http.close();
  }

  void clear() => _cache.clear();

  Future<List<DiscoveryItem>> find(Feed feed, [String term = '']) {
    final q = term.trim().replaceAll(RegExp(r'\s+'), ' ');
    if (movieQuery(q) || q.length > 120) return Future.value([]);
    final key = (feed, q.toLowerCase());
    final now = DateTime.now();
    _cache.removeWhere((_, record) => record.$1.isBefore(now));
    final cached = _cache[key];
    if (cached != null) return cached.$2;
    if (_cache.length >= 32) _cache.remove(_cache.keys.first);
    final pending = _load(feed, q).catchError((Object error) {
      _cache.remove(key);
      if (error is DiscoveryFailure) throw error;
      throw const DiscoveryFailure(
        'Can’t reach YouTube. Check your connection.',
      );
    });
    _cache[key] = (now.add(Duration(minutes: q.isEmpty ? 30 : 5)), pending);
    return pending;
  }

  Future<List<dynamic>> _get(String method, Map<String, String> args) async {
    final request =
        http.Request(
            'GET',
            Uri.https('youtube.googleapis.com', '/youtube/v3/$method', args),
          )
          ..followRedirects = false
          ..headers['x-goog-api-key'] = _credential
          ..headers['X-Android-Package'] = androidPackage
          ..headers['X-Android-Cert'] = const String.fromEnvironment(
            'ANDROID_CERT_SHA1',
            defaultValue: kDebugMode
                ? ''
                : 'A2629F309D9F72A0B8A6A9926541985DC5FC6812',
          );
    final response = await _http
        .send(request)
        .then(http.Response.fromStream)
        .timeout(const Duration(seconds: 15));
    if (response.statusCode != 200) {
      final body = response.body;
      if (response.statusCode == 429 ||
          body.contains('quotaExceeded') ||
          body.contains('dailyLimitExceeded')) {
        throw const DiscoveryFailure(
          'YouTube request limit reached. Try again later.',
        );
      }
      if (response.statusCode == 400 || response.statusCode == 403) {
        throw const DiscoveryFailure(
          'YouTube access unavailable. Check your key and API restrictions in Profile.',
        );
      }
      throw const DiscoveryFailure('YouTube is unavailable right now.');
    }
    final data = jsonDecode(utf8.decode(response.bodyBytes));
    return data['items'] as List? ?? [];
  }

  Future<List<DiscoveryItem>> _load(Feed feed, String q) async {
    final podcast = feed == Feed.podcasts;
    final chart = feed == Feed.trending;
    final ids = <String>[];
    if (!chart) {
      final topic = podcast ? 'podcast' : 'official audio';
      final term = q.isEmpty
          ? (podcast ? 'podcast' : 'official song')
          : podcast && _podcast.hasMatch(q)
          ? q
          : '$q $topic';
      final matches = await _get('search', {
        'part': 'snippet',
        'type': 'video',
        'regionCode': region,
        'q': '$term -trailer -movie -teaser -shorts',
        'maxResults': '40',
        'fields': 'items(id/videoId)',
        'safeSearch': 'moderate',
        'videoEmbeddable': 'true',
        'videoSyndicated': 'true',
        if (podcast) 'videoDuration': 'long' else 'videoCategoryId': '10',
        if (q.isEmpty) ...{
          'order': 'viewCount',
          'publishedAfter': DateTime.now()
              .toUtc()
              .subtract(const Duration(days: 30))
              .toIso8601String(),
        },
      });
      for (final item in matches) {
        final id = item['id']?['videoId'];
        if (id is String && _id.hasMatch(id) && !ids.contains(id)) ids.add(id);
      }
      if (ids.isEmpty) return [];
    }
    final rows = await _videos(ids, chart);
    final results = rows
        .map((row) => DiscoveryItem.parse(row, feed))
        .whereType<DiscoveryItem>()
        .toList();
    if (!chart && q.isEmpty) {
      results.sort((a, b) => (b.views ?? 0).compareTo(a.views ?? 0));
    } else if (!chart) {
      results.sort((a, b) => ids.indexOf(a.id).compareTo(ids.indexOf(b.id)));
    }
    return results;
  }

  /// Saved lists contain IDs only. Refresh titles and embed permissions on open.
  Future<List<DiscoveryItem>> resolve(List<String> saved) async {
    final ids = saved.where(DiscoveryItem.validId).toSet().toList();
    final items = <String, DiscoveryItem>{};
    for (var start = 0; start < ids.length; start += 50) {
      final rows = await _videos(ids.skip(start).take(50).toList(), false);
      for (final row in rows) {
        final item =
            DiscoveryItem.parse(row, Feed.songs) ??
            DiscoveryItem.parse(row, Feed.podcasts);
        if (item != null) items[item.id] = item;
      }
    }
    return ids.map((id) => items[id]).whereType<DiscoveryItem>().toList();
  }

  Future<List<Map<String, dynamic>>> _videos(
    List<String> ids,
    bool chart,
  ) async {
    final rows = await _get('videos', {
      'part': 'snippet,contentDetails,statistics,status',
      'fields': 'items(id,snippet(title,channelTitle,categoryId,liveBroadcastContent),contentDetails/duration,statistics/viewCount,status/embeddable)',
      if (chart) ...{
        'chart': 'mostPopular',
        'regionCode': region,
        'videoCategoryId': '10',
        'maxResults': '40',
      } else
        'id': ids.join(','),
    });
    return rows.whereType<Map<String, dynamic>>().toList();
  }
}
