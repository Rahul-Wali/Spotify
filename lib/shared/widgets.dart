import 'package:material_ui/material_ui.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:go_router/go_router.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'dart:io';
import '../features/library/edit.dart';
import '../features/library/media.dart';
import '../app/theme.dart';
import '../features/catalog/domain/catalog.dart';
import 'session.dart';

class Art extends StatelessWidget {
  final String path;
  final double size;
  final bool circle;
  const Art(this.path, {this.size = 56, this.circle = false, super.key});
  @override
  Widget build(BuildContext context) {
    final px = (size * MediaQuery.devicePixelRatioOf(context))
        .clamp(48, 1080)
        .round();
    Widget missing() => const ColoredBox(
      color: raised,
      child: Center(child: Icon(Icons.graphic_eq_rounded, color: mint)),
    );
    final image = path.startsWith('assets/')
        ? Image.asset(
            path,
            fit: BoxFit.cover,
            cacheWidth: px,
            errorBuilder: (_, _, _) => missing(),
          )
        : path.startsWith('https://')
        ? CachedNetworkImage(
            imageUrl: path,
            memCacheWidth: px,
            fit: BoxFit.cover,
            errorWidget: (_, _, _) => missing(),
          )
        : path.startsWith('/')
        ? Image.file(
            File(path),
            fit: BoxFit.cover,
            cacheWidth: px,
            errorBuilder: (_, _, _) => missing(),
          )
        : missing();
    return ClipRRect(
      borderRadius: BorderRadius.circular(
        circle
            ? size
            : size > 100
            ? 18
            : 10,
      ),
      child: SizedBox.square(dimension: size, child: image),
    );
  }
}

Widget heading(String title, {Widget? action}) => Padding(
  padding: const EdgeInsets.fromLTRB(20, 24, 16, 12),
  child: Row(
    children: [
      Expanded(
        child: Text(
          title,
          style: const TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.w700,
            letterSpacing: -.4,
          ),
        ),
      ),
      ?action,
    ],
  ),
);
Widget label(
  String title, {
  double size = 15,
  Color color = Colors.white,
  int lines = 1,
}) => Text(
  title,
  overflow: TextOverflow.ellipsis,
  maxLines: lines,
  style: TextStyle(
    fontSize: size,
    fontWeight: size < 14 ? FontWeight.w400 : FontWeight.w600,
    color: color,
  ),
);
Widget action(String title, IconData icon, VoidCallback tap, {Color? color}) =>
    IconButton(
      tooltip: title,
      icon: Icon(icon, color: color),
      onPressed: tap,
    );
Widget empty(String text, {VoidCallback? retry}) => Padding(
  padding: const EdgeInsets.all(32),
  child: Center(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          text,
          textAlign: TextAlign.center,
          style: const TextStyle(color: muted),
        ),
        if (retry != null)
          TextButton(onPressed: retry, child: const Text('Try again')),
      ],
    ),
  ),
);
void openEntry(BuildContext c, Session s, Entry e, [List<Entry>? group]) {
  if (e.kind != Kind.song) {
    s.remember([e]);
    c.push(e.route);
    return;
  }
  final list = group?.where((x) => x.kind == Kind.song).toList() ?? [e];
  s.transport?.start(list, list.indexOf(e));
}

class MusicTile extends ConsumerWidget {
  final Entry item;
  final List<Entry>? group;
  final Widget? trailing;
  final VoidCallback? tap;
  const MusicTile(this.item, {super.key, this.group, this.trailing, this.tap});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(sessionProvider);
    final e = item;
    final active = e == s.now;
    return ListTile(
      contentPadding: const EdgeInsets.only(left: 20, right: 8),
      leading: Art(e.art, size: 50, circle: e.kind == Kind.artist),
      title: label(e.title, color: active ? mint : Colors.white),
      subtitle: label(e.label, size: 13, color: muted),
      onTap: tap ?? () => openEntry(context, s, e, group),
      onLongPress: e.kind == Kind.song ? () => options(context, s, e) : null,
      trailing:
          trailing ??
          (e.kind == Kind.song
              ? action(
                  'Song options',
                  Icons.more_vert,
                  () => options(context, s, e),
                )
              : const Icon(Icons.chevron_right, color: muted)),
    );
  }
}

class Shelf extends ConsumerWidget {
  final String name;
  final List<Entry> items;
  const Shelf(this.name, this.items, {super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (items.isEmpty) return const SizedBox.shrink();
    final s = ref.watch(sessionProvider);
    final side = (MediaQuery.sizeOf(context).width * .39).clamp(130.0, 190.0);
    return Column(
      children: [
        heading(name),
        SizedBox(
          height: side + MediaQuery.textScalerOf(context).scale(56),
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 20),
            itemCount: items.length,
            separatorBuilder: (_, _) => const SizedBox(width: 14),
            itemBuilder: (_, i) {
              final e = items[i];
              return SizedBox(
                width: side,
                child: InkWell(
                  borderRadius: BorderRadius.circular(16),
                  onTap: () => openEntry(context, s, e, items),
                  onLongPress: e.kind == Kind.song
                      ? () => options(context, s, e)
                      : null,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Art(e.art, size: side, circle: e.kind == Kind.artist),
                      const SizedBox(height: 8),
                      label(e.title),
                      label(e.label, color: muted, size: 13),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

Widget like(Session s, Entry e) {
  final liked = s.liked.contains(e.id);
  return action(
    liked ? 'Unlike' : 'Like',
    liked ? Icons.favorite : Icons.favorite_border,
    () => s.toggle(s.liked, e.id),
    color: liked ? mint : null,
  );
}

Future<void> sheet(BuildContext c, List<Widget> children) =>
    showModalBottomSheet<void>(
      context: c,
      showDragHandle: true,
      useSafeArea: true,
      isScrollControlled: true,
      builder: (_) =>
          SafeArea(child: ListView(shrinkWrap: true, children: children)),
    );
void options(BuildContext c, Session s, Entry e) {
  Widget option(String title, IconData icon, VoidCallback fn) => ListTile(
    leading: Icon(icon),
    title: Text(title),
    onTap: () {
      Navigator.pop(c);
      fn();
    },
  );
  sheet(c, [
    ListTile(
      leading: Art(e.art),
      title: label(e.title),
      subtitle: Text(e.subtitle),
    ),
    const Divider(),
    option(
      s.liked.contains(e.id) ? 'Unlike' : 'Like',
      Icons.favorite_border,
      () => s.toggle(s.liked, e.id),
    ),
    option('Add to playlist', Icons.playlist_add, () => addToMix(c, s, e)),
    if (e.downloadable || s.offline.containsKey(e.id))
      option(
        s.offline.containsKey(e.id) ? 'Remove download' : 'Download',
        Icons.download,
        () => download(s, e),
      ),
    option('Add to queue', Icons.queue_music, () => s.transport?.append(e)),
    if (e.artist.isNotEmpty)
      option(
        'View artist',
        Icons.person_outline,
        () => c.push('/item/artist/${e.artist}'),
      ),
    if (e.album.isNotEmpty)
      option(
        'View album',
        Icons.album_outlined,
        () => c.push('/item/album/${e.album}'),
      ),
  ]);
}
