import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:pulse_music/features/library/media.dart';
import 'package:pulse_music/main.dart' as app;
import 'package:pulse_music/features/player/player.dart';
import 'package:pulse_music/shared/session.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pulse_music/features/home/home.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('Android playback and navigation', (t) async {
    await app.main();
    Future<void> waitFor(bool Function() ready) async {
      for (int i = 0; i < 120; i++) {
        await t.pump(const Duration(milliseconds: 250));
        if (ready()) return;
      }
      fail('Timed out waiting for Pulse');
    }

    await waitFor(
      () =>
          find.text('Continue as guest').evaluate().isNotEmpty ||
          find.byType(Home).evaluate().isNotEmpty,
    );
    if (find.text('Continue as guest').evaluate().isNotEmpty) {
      await t.tap(find.text('Continue as guest'));
    }
    await waitFor(() => find.text('Solar Flare').evaluate().isNotEmpty);
    final s = ProviderScope.containerOf(
      t.element(find.byType(Home)),
      listen: false,
    ).read(sessionProvider);
    await t.ensureVisible(find.text('Solar Flare').first);
    await t.tap(find.text('Solar Flare').first);
    final player = s.transport!;
    await waitFor(() => player.playing);
    player.seek(const Duration(seconds: 6));
    await waitFor(() => s.now != null);
    final position = await player.position
        .firstWhere((time) => time.inSeconds >= 5)
        .timeout(const Duration(seconds: 10));
    expect(position.inSeconds, greaterThanOrEqualTo(5));
    await t.tap(find.text('Your Library'));
    await t.pump(const Duration(milliseconds: 500));
    expect(find.byType(MiniPlayer), findsOneWidget);
    player.toggle();
    await waitFor(() => !player.playing);
    player.toggle();
    await waitFor(() => player.playing);
    final id = s.now!.id;
    // Let the decoder reach the end, then require actual position updates
    // from the new source. Metadata alone can change even if loading stalls.
    player.seek(const Duration(seconds: 19));
    await waitFor(() => s.now?.id != id && player.playing);
    await player.position
        .firstWhere((d) => d.inMilliseconds > 250 && d.inSeconds < 5)
        .timeout(const Duration(seconds: 10));
    player.previous();
    await waitFor(() => s.now!.id == id && player.playing);
    player.next();
    await waitFor(() => s.now!.id != id && player.playing);
    player.previous();
    await waitFor(() => s.now!.id == id && player.playing);
    player.toggle();
    await t.tap(find.byType(MiniPlayer));
    await t.pumpAndSettle();
    expect(find.byType(Player), findsOneWidget);
    await t.tap(find.byTooltip('Like'));
    await t.pumpAndSettle();
    expect(s.liked, contains(id));
    await t.tap(find.byTooltip('Unlike'));
    await download(s, s.now!);
    expect(s.offline.containsKey(id), true);
    await download(s, s.now!);
    expect(s.offline.containsKey(id), false);
    s.messenger.currentState?.removeCurrentSnackBar();
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('Queue'));
    await t.pumpAndSettle();
    expect(find.byType(QueueScreen), findsOneWidget);
  });
}
