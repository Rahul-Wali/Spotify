import 'package:flutter_test/flutter_test.dart';
import 'package:pulse_music/features/discovery/collection.dart';
import 'package:pulse_music/features/discovery/frame.dart';
import 'package:pulse_music/features/discovery/youtube.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('official embed document validates IDs and carries no key', () {
    final page = playerDocument('12345678abc');
    expect(page, contains('https://www.youtube.com/iframe_api'));
    expect(page, contains('controls:1'));
    expect(page, contains('fs:1'));
    expect(page, contains(playerOrigin));
    expect(page, contains('document.hidden'));
    expect(page, isNot(contains('api-key')));
    expect(page, isNot(contains('music.youtube.com')));
    expect(() => playerDocument('abc"</script>'), throwsFormatException);
    expect(playerError('error:150'), contains('disabled'));
  });
  test('queue selection survives reordering and deletion', () {
    final entries = List.generate(
      4,
      (i) => DiscoveryItem('12345678ab$i', 'Song $i', 'Artist', null, 180),
    );
    final queue = OnlineQueue(entries, 1);
    queue.move(1, 3);
    expect(queue.current, entries[1]);
    queue.remove(0);
    expect(queue.index, 2);
    queue.remove(queue.index);
    expect(queue.current, entries[1]);
    expect(queue.select(3), isFalse);
    expect(queue.select(1), isTrue);
    expect(queue.current, entries[3]);
    expect(entries, hasLength(4));
  });
  test('YouTube lists persist IDs by account and protect favourites', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    OnlineLibrary load([String scope = 'demo']) => OnlineLibrary(prefs, scope);
    const id = '12345678abc';
    const likes = OnlineLibrary.liked;
    load()
      ..nameList('Gym')
      ..toggle('Gym', id)
      ..toggle(likes, id)
      ..nameList('Run', old: 'Gym');
    final restored = load();
    expect(restored.contains('Run', id), isTrue);
    expect(restored.contains(likes, id), isTrue);
    expect(load('another').contains(likes, id), isFalse);
    restored
      ..toggle(likes, id)
      ..delete('Run')
      ..delete(likes);
    expect(load().lists, {likes: <String>[]});
  });
}
