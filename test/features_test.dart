import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:pulse_music/app/app.dart';
import 'package:pulse_music/features/auth/auth.dart';
import 'package:pulse_music/features/catalog/domain/catalog.dart';
import 'package:pulse_music/features/player/lyrics.dart';
import 'package:pulse_music/shared/session.dart';
import 'package:pulse_music/features/catalog/cloud.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show SupabaseClient;

class Disconnected extends DemoCatalog {
  @override
  Future<List<Entry>> page(String query, int offset) async =>
      throw Exception('offline');
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test(
    'library edits, recent plays and account isolation survive reload',
    () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      Session create([String id = 'demo']) =>
          Session(DemoCatalog(), prefs: prefs, scope: id);
      final s = create();
      await s.init();
      final a = s.home[0], b = s.home[1];
      s.toggle(s.liked, a.id);
      s.played(b);
      s.played(b);
      s.record(s.history, 'test');
      final p = s.edit(name: 'New');
      s.add(p, a);
      s.add(s.playlists.first, b);
      expect(s.playlists.first.tracks, [a.id, b.id]);
      s.edit(old: s.playlists.first, name: 'Road', ids: [b.id, a.id]);
      final restored = create();
      expect(restored.playlists.single.title, 'Road');
      expect(restored.playlists.single.tracks, [b.id, a.id]);
      expect(restored.liked, [a.id]);
      expect(restored.history, ['test']);
      expect(restored.recent, [b.id]);
      expect(restored.plays[b.id], 2);
      expect(restored.mostPlayed.first, b.id);
      expect(create("another").mostPlayed, isEmpty);
      expect(create('different-user').playlists, isEmpty);
      restored.removeMix(restored.playlists.single);
      restored.toggle(restored.liked, a.id);
      expect(create().liked, isEmpty);
      expect(create().playlists, isEmpty);
    },
  );
  test('catalog failures become recoverable state', () async {
    final s = Session(Disconnected());
    await s.init();
    expect(s.error, isNotNull);
    expect(s.loading, false);
  });
  test('demo search and pagination', () async {
    final repo = DemoCatalog();
    expect(
      (await repo.page('mIRA', 0)).any((e) => e.kind == Kind.artist),
      true,
    );
    expect(await repo.page('not here', 0), isEmpty);
    expect(await repo.page('', 30), isEmpty);
  });
  test('cloud mapper orders a playlist and parses authorized lyric times', () {
    final client = SupabaseClient('https://example.invalid', '');
    final repo = CloudCatalog(client);
    final item = repo.parse(Kind.playlist, {
      'id': '1',
      'title': 'A',
      'playlist_songs': [
        {'position': 1, 'song_id': 'b'},
        {'position': 0, 'song_id': 'a'},
      ],
    });
    expect(item.tracks, ['a', 'b']);
    final song = repo.parse(Kind.song, {
      'id': '2',
      'title': 'B',
      'lyrics': {'0': 'A', '2000': 'B'},
    });
    expect(
      lineAt(song.lyrics.keys.toList(), const Duration(milliseconds: 1999)),
      0,
    );
    expect(lineAt(song.lyrics.keys.toList(), const Duration(seconds: 2)), 1);
    client.dispose();
  });
  testWidgets('guest onboarding works without credentials', (t) async {
    bool guest = false;
    await t.pumpWidget(
      MaterialApp(home: Welcome(null, () => guest = true, done: () {})),
    );
    await t.ensureVisible(find.text('Continue as guest'));
    await t.tap(find.text('Continue as guest'));
    await t.pumpAndSettle();
    expect(guest, true);
    expect(find.text('Sign in'), findsNothing);
  });
  testWidgets('compact phone navigation, playlist editor and profile', (
    t,
  ) async {
    t.view.physicalSize = const Size(320, 640);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    await t.pumpWidget(const ProviderScope(child: Pulse()));
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('Profile'));
    await t.pumpAndSettle();
    expect(find.text('Audio quality'), findsOneWidget);
    await t.pageBack();
    await t.pumpAndSettle();
    await t.tap(find.text('Your Library'));
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('New playlist'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextFormField).first, 'Drive');
    await t.pump();
    await t.tap(find.text('Save'));
    await t.pumpAndSettle();
    expect(find.text('Drive'), findsOneWidget);
    await t.tap(find.text('Drive'));
    await t.pumpAndSettle();
    expect(find.text('Add songs'), findsOneWidget);
    await t.tap(find.text('Add songs'));
    await t.pumpAndSettle();
    await t.tap(find.text('Solar Flare'));
    await t.pumpAndSettle();
    await t.pageBack();
    await t.pumpAndSettle();
    expect(find.text('Solar Flare'), findsOneWidget);
    await t.tap(find.byTooltip('Remove from playlist'));
    await t.pumpAndSettle();
    expect(find.text('No tracks yet.'), findsOneWidget);
  });
}
