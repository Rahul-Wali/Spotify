import 'package:flutter_test/flutter_test.dart';
import 'package:pulse_music/features/player/order.dart';
import 'package:pulse_music/features/catalog/domain/catalog.dart';

void main() {
  final songs = DemoCatalog.entries.take(3).toList();
  test('reorder preserves the active occurrence', () {
    final order = PlayOrder()..reset(songs, 1);
    order.reorder(1, 3);
    expect(order.index, 2);
    expect(order.items.last, songs[1]);
    order.delete(0);
    expect(order.index, 1);
    order.delete(1);
    expect(order.index, 0);
    order.delete(0);
    expect(order.index, -1);
  });
  test('shuffle and repeat obey queue boundaries', () {
    final order = PlayOrder()..reset(songs, 0, shuffle: true);
    expect({order.index, order.step(1), order.step(1)}.length, 3);
    expect(order.step(1), isNull);
    order.loop = 1;
    expect(order.step(1, automatic: true), order.index);
    order.loop = 2;
    expect(order.step(1), order.order.first);
  });
}
