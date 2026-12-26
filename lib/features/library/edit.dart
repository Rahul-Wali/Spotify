import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';
import '../../shared/session.dart';
import '../../shared/widgets.dart';
import '../catalog/domain/catalog.dart';
import 'media.dart';

Future<Entry?> editMix(
  BuildContext context,
  Session s, {
  Entry? mix,
  Entry? song,
}) async {
  String title = mix?.title ?? '',
      description = mix?.description ?? '',
      art = mix?.art ?? song?.art ?? '';
  return showDialog<Entry>(
    context: context,
    builder: (c) => StatefulBuilder(
      builder: (c, set) => AlertDialog(
        title: Text(mix == null ? 'New playlist' : 'Edit playlist'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Art(art, size: 100),
              TextButton(
                onPressed: () async {
                  final path = await pickArt(s);
                  if (c.mounted && path != null) set(() => art = path);
                },
                child: Text(
                  s.account == null ? 'Choose cover' : 'Upload public cover',
                ),
              ),
              TextFormField(
                initialValue: title,
                maxLength: 120,
                autofocus: true,
                decoration: const InputDecoration(labelText: 'Name'),
                onChanged: (v) => set(() => title = v),
              ),
              TextFormField(
                initialValue: description,
                maxLength: 300,
                decoration: const InputDecoration(labelText: 'Description'),
                onChanged: (v) => description = v,
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => c.pop(), child: const Text('Cancel')),
          FilledButton(
            onPressed: title.trim().isEmpty
                ? null
                : () => Navigator.pop(
                    c,
                    s.edit(
                      old: mix,
                      name: title.trim(),
                      description: description.trim(),
                      cover: art,
                      ids: song == null ? null : [song.id],
                    ),
                  ),
            child: const Text('Save'),
          ),
        ],
      ),
    ),
  );
}

void addToMix(BuildContext context, Session s, Entry song) {
  sheet(context, [
    ListTile(
      leading: const Icon(Icons.add),
      title: const Text('New playlist'),
      onTap: () {
        Navigator.pop(context);
        editMix(context, s, song: song);
      },
    ),
    for (final mix in s.playlists)
      ListTile(
        leading: Art(mix.art),
        title: label(mix.title),
        onTap: () {
          Navigator.pop(context);
          s.add(mix, song);
        },
      ),
  ]);
}

void manage(BuildContext context, Session s, Entry mix) {
  sheet(context, [
    ListTile(
      title: const Text('Edit playlist'),
      onTap: () {
        Navigator.pop(context);
        editMix(context, s, mix: mix);
      },
    ),
    ListTile(
      title: const Text('Add songs'),
      onTap: () {
        Navigator.pop(context);
        context.push('/browse?mix=${mix.id}');
      },
    ),
    if (mix.tracks.length > 1)
      ListTile(
        title: const Text('Reorder songs'),
        onTap: () {
          Navigator.pop(context);
          final ids = [...mix.tracks];
          showModalBottomSheet(
            context: context,
            showDragHandle: true,
            builder: (c) => StatefulBuilder(
              builder: (_, set) => ReorderableListView.builder(
                itemCount: ids.length,
                onReorderItem: (a, b) {
                  set(() => ids.insert(b, ids.removeAt(a)));
                  s.edit(old: mix, ids: ids);
                },
                itemBuilder: (_, i) => ListTile(
                  key: ValueKey(ids[i]),
                  leading: ReorderableDragStartListener(
                    index: i,
                    child: const Icon(Icons.drag_handle),
                  ),
                  title: label(
                    s.resolve(Kind.song, [ids[i]]).firstOrNull?.title ??
                        'Unavailable',
                  ),
                ),
              ),
            ),
          );
        },
      ),
    ListTile(
      title: const Text('Delete playlist'),
      onTap: () async {
        Navigator.pop(context);
        final ok = await showDialog<bool>(
          context: context,
          builder: (c) => AlertDialog(
            title: const Text('Delete playlist?'),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(c, false),
                child: const Text('Keep'),
              ),
              TextButton(
                onPressed: () => Navigator.pop(c, true),
                child: const Text('Delete'),
              ),
            ],
          ),
        );
        if (ok == true && context.mounted) {
          context.pop();
          s.removeMix(mix);
        }
      },
    ),
  ]);
}
