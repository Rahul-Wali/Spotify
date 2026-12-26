import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pulse_music/app/app.dart';
import 'package:pulse_music/features/discovery/access.dart';
import 'package:pulse_music/features/discovery/frame.dart';
import 'package:pulse_music/features/discovery/player.dart';
import 'package:pulse_music/features/discovery/youtube.dart';

/// A non-musical spoken test clip. The list response is a local fixture.
/// The official iframe, network playback and Android WebView are real.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets(
    'search opens the visible YouTube player and returns to results',
    (t) async {
      final repo = YouTubeCatalog(
        'fixture',
        'US',
        client: MockClient((r) async {
          const id = 'jNQXAC9IVRw';
          return http.Response(
            jsonEncode({
              'items': r.url.path.endsWith('search')
                  ? [
                      {
                        'id': {'videoId': id},
                      },
                    ]
                  : [
                      {
                        'id': id,
                        'status': {'embeddable': true},
                        'snippet': {
                          'title': 'Me at the zoo',
                          'channelTitle': 'jawed',
                          'categoryId': '10',
                        },
                        'contentDetails': {'duration': 'PT1M'},
                      },
                    ],
            }),
            200,
          );
        }),
      );
      addTearDown(repo.dispose);
      await t.pumpWidget(
        ProviderScope(
          overrides: [discoveryProvider.overrideWithValue(repo)],
          child: const Pulse(),
        ),
      );
      await t.pumpAndSettle();
      await t.tap(find.text('Search'));
      await t.pumpAndSettle();
      await t.enterText(find.byType(TextField), 'zoo');
      await t.pump(const Duration(milliseconds: 150));
      await t.pump(const Duration(seconds: 1));
      await t.pumpAndSettle();
      await t.tap(find.text('Me at the zoo'));
      await t.pump(const Duration(milliseconds: 500));
      expect(find.byType(OnlinePlayer), findsOneWidget);
      final view = t.state<YouTubeFrameState>(find.byType(YouTubeFrame));
      for (int i = 0; i < 120 && !view.started && view.failure == null; i++) {
        await t.pump(const Duration(milliseconds: 300));
      }
      expect(view.started, isTrue, reason: view.failure ?? view.status);
      final entering = find.byTooltip('Full screen');
      await t.tap(entering);
      for (var tries = 0; tries < 30; tries++) {
        await t.pump(const Duration(milliseconds: 150));
        final size = t.getSize(find.byType(YouTubeFrame));
        if (size.width > size.height && size.width > 500) break;
      }
      final expanded = t.getSize(find.byType(YouTubeFrame));
      expect(expanded.width, greaterThan(expanded.height));
      expect(expanded.width, greaterThan(500));
      expect(entering, findsNothing);
      expect(find.byTooltip('Add favourite'), findsNothing);
      expect(t.state(find.byType(YouTubeFrame)), same(view));
      expect(view.status, 'Playing on YouTube');
      await t.binding.handlePopRoute();
      for (var tries = 0; tries < 30; tries++) {
        await t.pump(const Duration(milliseconds: 150));
        if (t.getSize(find.byType(Scaffold).last).aspectRatio < 1) break;
      }
      expect(entering, findsOneWidget);
      expect(t.state(find.byType(YouTubeFrame)), same(view));
      expect(view.status, 'Playing on YouTube');
      await t.tap(find.byTooltip('Add favourite'));
      await t.pump(const Duration(milliseconds: 400));
      expect(find.byTooltip('Remove favourite'), findsOneWidget);
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      await t.pump(const Duration(milliseconds: 1000));
      expect(view.status, "Paused");
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await t.pageBack();
      await t.pumpAndSettle();
      expect(find.byType(YouTubeFrame), findsNothing);
      expect(find.text('Me at the zoo'), findsOneWidget);
    },
  );
}
