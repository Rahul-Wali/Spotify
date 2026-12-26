import 'dart:math';
import '../catalog/domain/catalog.dart';

/// An index permutation keeps duplicate tracks distinct in shuffle mode.
class PlayOrder {
  List<Entry> items = [];
  int index = -1, loop = 0;
  bool shuffled = false;
  List<int> order = [];
  void reset(List<Entry> entries, int start, {bool shuffle = false}) {
    items = List.of(entries);
    index = items.isEmpty ? -1 : start.clamp(0, items.length - 1);
    shuffled = shuffle;
    if (shuffle && items.isNotEmpty) index = Random().nextInt(items.length);
    rebuild();
  }

  void rebuild() {
    order = List.generate(items.length, (i) => i);
    if (shuffled && index >= 0) {
      order.remove(index);
      order.shuffle();
      order.insert(0, index);
    }
  }

  int? step(int direction, {bool automatic = false}) {
    if (index < 0) return null;
    if (automatic && loop == 1) return index;
    final target = order.indexOf(index) + direction;
    if (target >= order.length && loop != 2) return null;
    return index =
        order[target.clamp(-order.length, order.length) % order.length];
  }

  void reorder(int from, int to) {
    final playing = index;
    final positions = List.generate(items.length, (i) => i);
    if (to > from) to--;
    positions.insert(to, positions.removeAt(from));
    items.insert(to, items.removeAt(from));
    index = positions.indexOf(playing);
    rebuild();
  }

  bool delete(int i) {
    final active = i == index;
    items.removeAt(i);
    if (i < index || index >= items.length) index--;
    rebuild();
    return active;
  }
}
