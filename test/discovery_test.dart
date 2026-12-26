import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pulse_music/app/app.dart';
import 'package:pulse_music/features/discovery/access.dart';
import 'package:pulse_music/features/discovery/youtube.dart';

Map<String, dynamic> item(
  String title, {
  String category = '10',
  String duration = 'PT3M02S',
}) => {
  'id': '12345678abc',
  'status': {'embeddable': true},
  'snippet': {
    'title': title,
    'channelTitle': 'Test Studio',
    'categoryId': category,
  },
  'contentDetails': {'duration': duration},
  'statistics': {'viewCount': '124'},
};
void main() {
  late List<http.Request> requests;
  late YouTubeCatalog catalog;
  setUp(() {
    requests = [];
    catalog = YouTubeCatalog(
      'fixture',
      'IN',
      client: MockClient((request) async {
        requests.add(request);
        if (request.url.path.endsWith('search')) {
          return http.Response(
            jsonEncode({
              'items': [
                {
                  'id': {'videoId': '12345678abc'},
                },
              ],
            }),
            200,
          );
        }
        return http.Response(
          jsonEncode({
            'items': [item('Sound in Motion'), item('Action Movie Trailer')],
          }),
          200,
        );
      }),
    );
  });
  tearDown(() => catalog.dispose());
  test('movie and trailer requests never leave the app', () async {
    for (final q in [
      'full movie',
      'Trailer HD',
      'टीज़र',
      'new film',
      'ट्रेलर',
      'trailer_2026',
    ]) {
      expect(await catalog.find(Feed.songs, q), isEmpty);
    }
    expect(requests, isEmpty);
  });
  test(
    'chart is music-only, attributed to the selected country and cached',
    () async {
      final result = await catalog.find(Feed.trending);
      expect(result.single.title, 'Sound in Motion');
      expect(result.single.views, 124);
      expect(result.single.id, '12345678abc');
      await catalog.find(Feed.trending);
      final request = requests.single;
      expect(request.url.queryParameters['videoCategoryId'], '10');
      expect(request.url.queryParameters['regionCode'], 'IN');
      expect(request.url.toString(), isNot(contains('fixture')));
      expect(
        request.headers['X-Android-Package'],
        'com.pulsemusic.app.fullscreenqa',
      );
      expect(request.headers['x-goog-api-key'], 'fixture');
    },
  );
  test('podcasts require long-form metadata and songs exclude other media', () {
    expect(
      DiscoveryItem.parse(
        item('Talk Podcast', category: '22', duration: 'PT1H3M'),
        Feed.podcasts,
      )?.seconds,
      3780,
    );
    expect(DiscoveryItem.parse(item('Talk Podcast'), Feed.podcasts), isNull);
    expect(
      DiscoveryItem.parse(item('Tutorial', category: '22'), Feed.songs),
      isNull,
    );
    expect(
      DiscoveryItem.parse(item('Live', duration: 'PT35S'), Feed.songs),
      isNull,
    );
    expect(DiscoveryItem.parse(item('Interview'), Feed.songs), isNull);
    expect(DiscoveryItem.parse(item('Film trailer'), Feed.songs), isNull);
  });
  test('popular uploads use view count and podcast duration filters', () async {
    await catalog.find(Feed.podcasts);
    final args = requests.first.url.queryParameters;
    expect(args['videoDuration'], 'long');
    expect(args['videoEmbeddable'], 'true');
    expect(args['videoSyndicated'], 'true');
    expect(args['order'], 'viewCount');
    expect(DateTime.parse(args['publishedAfter']!).isUtc, isTrue);
  });
  test('saved lists omit disabled embeds and malformed ids', () async {
    expect(
      DiscoveryItem.parse(
        item('Unavailable')..['status'] = {'embeddable': false},
        Feed.songs,
      ),
      isNull,
    );
    expect(
      (await catalog.resolve(['12345678abc', 'bad'])).single.id,
      '12345678abc',
    );
    expect(requests.single.url.queryParameters['id'], '12345678abc');
  });
  test('quota failure is recoverable and does not poison cache', () async {
    int calls = 0;
    final api = YouTubeCatalog(
      'fixture',
      'IN',
      client: MockClient(
        (_) async => calls++ == 0
            ? http.Response('quotaExceeded', 403)
            : http.Response('{"items":[]}', 200),
      ),
    );
    addTearDown(api.dispose);
    await expectLater(
      api.find(Feed.trending),
      throwsA(isA<DiscoveryFailure>()),
    );
    expect(await api.find(Feed.trending), isEmpty);
    expect(calls, 2);
  });
  testWidgets('online discovery, debounce, movie block and Pulse-only mode', (
    t,
  ) async {
    await t.pumpWidget(
      ProviderScope(
        overrides: [discoveryProvider.overrideWithValue(catalog)],
        child: const Pulse(),
      ),
    );
    await t.pumpAndSettle();
    expect(find.text('YouTube charts'), findsOneWidget);
    await t.tap(find.text('Search'));
    await t.pumpAndSettle();
    final field = find.byType(TextField);
    await t.enterText(field, 'trailer');
    await t.pumpAndSettle();
    expect(find.textContaining('Movies and trailers'), findsOneWidget);
    expect(requests, hasLength(1));
    await t.enterText(field, 'Mel');
    await t.pump(const Duration(milliseconds: 150));
    await t.enterText(field, 'Melody');
    await t.pump(const Duration(milliseconds: 100));
    await t.pump(const Duration(seconds: 1));
    await t.pumpAndSettle();
    expect(find.text('Sound in Motion'), findsOneWidget);
    expect(requests.where((r) => r.url.path.endsWith('/search')), hasLength(1));
    await t.tap(find.text('Pulse only'));
    await t.enterText(field, 'solar');
    await t.pump(const Duration(seconds: 1));
    await t.pumpAndSettle();
    expect(find.text('Solar Flare'), findsOneWidget);
    expect(requests, hasLength(3));
  });
}
