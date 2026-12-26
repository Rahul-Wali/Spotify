import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../app/theme.dart';
import '../../shared/session.dart';
import '../../shared/widgets.dart';
import 'access.dart';
import 'youtube.dart';

final onlineLibrary = ChangeNotifierProvider<OnlineLibrary>((ref) {
  final scope = ref.watch(sessionProvider.select((s) => s.scope));
  return OnlineLibrary(ref.read(sessionProvider).prefs, scope);
});

/// Device-only lists of video IDs. These are independent of a YouTube account.
class OnlineLibrary extends ChangeNotifier {
  final SharedPreferences? prefs;
  final String key;
  static const liked = 'Favourites';
  final lists = <String, List<String>>{liked: []};
  OnlineLibrary(this.prefs, String scope) : key = 'youtube-lists-$scope' {
    final raw = prefs?.getString(key);
    if (raw == null) return;
    try {
      final data = jsonDecode(raw) as Map<String, dynamic>;
      for (final entry in data.entries) {
        lists[entry.key] = List<String>.from(entry.value)
            .where(DiscoveryItem.validId)
            .toSet()
            .toList();
      }
    } catch (_) {
      /* Corrupt preferences must not affect Pulse playback. */
    }
  }
  void _save() {
    prefs?.setString(key, jsonEncode(lists));
    notifyListeners();
  }

  bool contains(String name, String id) => lists[name]?.contains(id) ?? false;
  void toggle(String name, String id) {
    if (!DiscoveryItem.validId(id)) return;
    final list = lists[name];
    if (list == null) return;
    if (!list.remove(id)) list.insert(0, id);
    _save();
  }

  void nameList(String name, {String? old}) {
    if (name.trim().isEmpty || lists.containsKey(name) || old == liked) return;
    lists[name] = lists.remove(old) ?? [];
    _save();
  }

  void delete(String name) {
    if (name == liked) return;
    lists.remove(name);
    _save();
  }
}

class OnlineQueue {
  final List<DiscoveryItem> items;
  int index;
  OnlineQueue(List<DiscoveryItem> group, this.index) : items = List.of(group);
  DiscoveryItem get current => items[index];
  bool select(int i) {
    if (i < 0 || i >= items.length || i == index) return false;
    index = i;
    return true;
  }

  void remove(int i) {
    if (i == index) return;
    items.removeAt(i);
    if (i < index) index--;
  }

  void move(int from, int to) {
    final active = current;
    items.insert(to, items.removeAt(from));
    index = items.indexOf(active);
  }
}

void playOnline(BuildContext c, List<DiscoveryItem> items, int index) {
  FocusScope.of(c).unfocus();
  c.push('/youtube', extra: OnlineQueue(items, index));
}

Future<String?> nameOnlineList(
  BuildContext context,
  OnlineLibrary library, {
  String? old,
}) async {
  String value = old ?? '';
  final name = await showDialog<String>(
    context: context,
    builder: (c) => StatefulBuilder(
      builder: (c, set) => AlertDialog(
        title: Text(old == null ? 'New YouTube playlist' : 'Rename playlist'),
        content: TextFormField(
          autofocus: true,
          maxLength: 70,
          initialValue: value,
          decoration: InputDecoration(
            labelText: 'Name',
            errorText: library.lists.containsKey(value) && old != value
                ? 'Already in use'
                : null,
          ),
          onChanged: (v) => set(() => value = v.trim()),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: value.isEmpty || library.lists.containsKey(value)
                ? null
                : () => Navigator.pop(c, value),
            child: const Text('Save'),
          ),
        ],
      ),
    ),
  );
  if (name != null) library.nameList(name, old: old);
  return name;
}

Future<void> saveOnline(
  BuildContext c,
  OnlineLibrary library,
  DiscoveryItem item,
) async {
  final choice = await showModalBottomSheet<String>(
    context: c,
    showDragHandle: true,
    builder: (context) => ListView(
      shrinkWrap: true,
      children: [
        ListTile(
          title: label(item.title, lines: 2),
          subtitle: const Text('Keep on this device'),
        ),
        ListTile(
          leading: const Icon(Icons.add),
          title: const Text('New YouTube playlist'),
          onTap: () => Navigator.pop(context, ''),
        ),
        for (final name in library.lists.keys)
          ListTile(
            title: label(name),
            leading: Icon(
              name == OnlineLibrary.liked
                  ? Icons.favorite
                  : Icons.playlist_play,
            ),
            trailing: Icon(
              library.contains(name, item.id)
                  ? Icons.check_circle
                  : Icons.add_circle_outline,
            ),
            onTap: () => Navigator.pop(context, name),
          ),
      ],
    ),
  );
  if (!c.mounted || choice == null) return;
  final name = choice.isEmpty ? await nameOnlineList(c, library) : choice;
  if (name == null || !c.mounted) return;
  library.toggle(name, item.id);
  ScaffoldMessenger.of(c).showSnackBar(
    SnackBar(
      content: Text(
        library.contains(name, item.id)
            ? 'Saved to $name'
            : 'Removed from $name',
      ),
    ),
  );
}

class OnlineCollections extends ConsumerWidget {
  const OnlineCollections({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final library = ref.watch(onlineLibrary);
    return ListView(
      children: [
        ListTile(
          leading: const Icon(Icons.add_circle_outline, color: mint),
          title: const Text('New YouTube playlist'),
          subtitle: const Text('Saved on this device'),
          onTap: () => nameOnlineList(context, library),
        ),
        for (final entry in library.lists.entries)
          ListTile(
            leading: Icon(
              entry.key == OnlineLibrary.liked
                  ? Icons.favorite
                  : Icons.playlist_play,
              color: mint,
            ),
            title: label(entry.key),
            subtitle: Text('${entry.value.length} saved'),
            onTap: () => context.push('/youtube-list', extra: entry.key),
            trailing: entry.key == OnlineLibrary.liked
                ? null
                : PopupMenuButton<String>(
                    onSelected: (action) async {
                      if (action == 'Rename') {
                        await nameOnlineList(context, library, old: entry.key);
                        return;
                      }
                      final confirmed = await showDialog<bool>(
                        context: context,
                        builder: (c) => AlertDialog(
                          title: const Text('Delete this playlist?'),
                          actions: [
                            TextButton(
                              onPressed: () => Navigator.pop(c),
                              child: const Text('Cancel'),
                            ),
                            TextButton(
                              onPressed: () => Navigator.pop(c, true),
                              child: const Text('Delete'),
                            ),
                          ],
                        ),
                      );
                      if (confirmed == true && context.mounted) {
                        library.delete(entry.key);
                      }
                    },
                    itemBuilder: (_) => [
                      for (final text in ['Rename', 'Delete'])
                        PopupMenuItem(value: text, child: Text(text)),
                    ],
                  ),
          ),
      ],
    );
  }
}

final _savedItems = FutureProvider.autoDispose
    .family<List<DiscoveryItem>, String>((ref, name) async {
      final catalog = ref.watch(discoveryProvider);
      if (catalog == null) return [];
      return catalog.resolve(
        List.of(ref.watch(onlineLibrary).lists[name] ?? []),
      );
    });

class SavedOnline extends ConsumerWidget {
  final String name;
  const SavedOnline(this.name, {super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final library = ref.watch(onlineLibrary);
    final ids = library.lists[name] ?? [];
    final rows = ref.watch(_savedItems(name));
    return Scaffold(
      appBar: AppBar(title: label(name, size: 20)),
      body: SafeArea(
        child: rows.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (_, _) => empty(
            'Could not load this list from YouTube.',
            retry: () => ref.invalidate(_savedItems(name)),
          ),
          data: (items) {
            if (ids.isEmpty) {
              return empty(
                'Use the heart or playlist button in the YouTube player to save items.',
              );
            }
            return ListView.builder(
              itemCount: ids.length,
              itemBuilder: (c, i) {
                final id = ids[i],
                    index = items.indexWhere((item) => item.id == ids[i]);
                return ListTile(
                  leading: Icon(
                    index < 0 ? Icons.block : Icons.play_circle_outline,
                    color: mint,
                  ),
                  title: label(
                    index < 0 ? 'Unavailable' : items[index].title,
                    lines: 2,
                  ),
                  subtitle: index < 0
                      ? null
                      : label(items[index].channel, color: muted, size: 13),
                  onTap: index < 0 ? null : () => playOnline(c, items, index),
                  trailing: action(
                    'Remove from list',
                    Icons.remove_circle_outline,
                    () => library.toggle(name, id),
                  ),
                );
              },
            );
          },
        ),
      ),
    );
  }
}
