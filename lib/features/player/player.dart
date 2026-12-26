import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../app/theme.dart';
import '../../shared/session.dart';
import '../../shared/widgets.dart';
import '../catalog/domain/catalog.dart';

Widget playButton(Transport t, {bool large = false}) => IconButton.filled(
  tooltip: t.playing ? 'Pause' : 'Play',
  style: IconButton.styleFrom(
    backgroundColor: large ? mint : Colors.white,
    foregroundColor: ink,
  ),
  iconSize: large ? 38 : 24,
  onPressed: t.toggle,
  icon: AnimatedSwitcher(
    duration: const Duration(milliseconds: 200),
    child: Icon(
      t.playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
      key: ValueKey(t.playing),
    ),
  ),
);

class MiniPlayer extends ConsumerWidget {
  const MiniPlayer({super.key});
  @override
  Widget build(BuildContext c, WidgetRef ref) {
    final s = ref.watch(sessionProvider);
    final e = s.now;
    final t = s.transport;
    return AnimatedSize(
      duration: const Duration(milliseconds: 260),
      curve: Curves.easeOut,
      child: e == null || t == null
          ? const SizedBox.shrink()
          : Container(
              margin: const EdgeInsets.fromLTRB(12, 4, 12, 2),
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(
                color: const Color(0xff253731),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Material(
                    color: Colors.transparent,
                    child: ListTile(
                      contentPadding: const EdgeInsets.symmetric(horizontal: 8),
                      onTap: () => c.push('/player'),
                      leading: Art(e.art, size: 46),
                      title: label(e.title),
                      subtitle: label(e.subtitle, color: muted, size: 12),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [like(s, e), playButton(t)],
                      ),
                    ),
                  ),
                  StreamBuilder(
                    stream: t.position,
                    builder: (_, v) => LinearProgressIndicator(
                      minHeight: 2,
                      value:
                          ((v.data?.inSeconds ?? 0) /
                                  (e.duration > 0 ? e.duration : 1))
                              .clamp(0.0, 1.0),
                      backgroundColor: raised,
                    ),
                  ),
                ],
              ),
            ),
    );
  }
}

class Player extends ConsumerWidget {
  const Player({super.key});
  @override
  Widget build(BuildContext c, WidgetRef ref) {
    final s = ref.watch(sessionProvider);
    final t = s.transport, e = s.now;
    if (e == null || t == null) {
      return Scaffold(appBar: AppBar(), body: empty('Your queue is empty.'));
    }
    final view = MediaQuery.sizeOf(c);
    final side = (view.width - 48).clamp(
      140.0,
      (view.height - 490).clamp(165.0, 480.0),
    );
    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        leading: action('Minimize', Icons.keyboard_arrow_down_rounded, c.pop),
        title: const Text(
          'NOW PLAYING',
          style: TextStyle(fontSize: 12, letterSpacing: 2),
        ),
        centerTitle: true,
        actions: [
          action('Song options', Icons.more_horiz, () => options(c, s, e)),
        ],
      ),
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xff244338), ink],
            stops: [0, .83],
          ),
        ),
        child: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
                child: Column(
                  children: [
                    AnimatedSwitcher(
                      duration: const Duration(milliseconds: 300),
                      child: Art(e.art, key: ValueKey(e.id), size: side),
                    ),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              label(e.title, size: 24),
                              InkWell(
                                onTap: () => c.push('/item/artist/${e.artist}'),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 8,
                                  ),
                                  child: label(
                                    e.subtitle,
                                    color: muted,
                                    size: 14,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        like(s, e),
                      ],
                    ),
                    Timeline(t, e),
                    const SizedBox(height: 12),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        action(
                          'Shuffle',
                          Icons.shuffle,
                          t.mix,
                          color: t.shuffled ? mint : muted,
                        ),
                        action(
                          'Previous',
                          Icons.skip_previous_rounded,
                          t.previous,
                        ),
                        playButton(t, large: true),
                        action('Next', Icons.skip_next_rounded, t.next),
                        action(
                          'Repeat',
                          t.loop == 1 ? Icons.repeat_one : Icons.repeat,
                          t.repeat,
                          color: t.loop == 0 ? muted : mint,
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        action(
                          'Lyrics',
                          Icons.lyrics_outlined,
                          () => c.push('/lyrics'),
                        ),
                        Expanded(
                          child: Center(
                            child: label(t.output, color: muted, size: 12),
                          ),
                        ),
                        action(
                          'Queue',
                          Icons.queue_music,
                          () => c.push('/queue'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class Timeline extends StatefulWidget {
  final Transport t;
  final Entry e;
  const Timeline(this.t, this.e, {super.key});
  @override
  State<Timeline> createState() => _TimelineState();
}

class _TimelineState extends State<Timeline> {
  double? drag;
  @override
  Widget build(BuildContext context) => StreamBuilder(
    stream: widget.t.position,
    builder: (_, v) {
      final max = widget.e.duration.clamp(1, 86400).toDouble();
      final sec =
          drag ?? ((v.data?.inMilliseconds ?? 0) / 1000).clamp(0.0, max);
      return Column(
        children: [
          Slider(
            padding: const EdgeInsets.symmetric(vertical: 16),
            value: sec,
            max: max,
            onChanged: (d) => setState(() => drag = d),
            onChangeEnd: (d) {
              widget.t.seek(Duration(milliseconds: (1000 * d).round()));
              setState(() => drag = null);
            },
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              label(clock(sec.floor()), color: muted, size: 12),
              label(clock(max.floor()), color: muted, size: 12),
            ],
          ),
        ],
      );
    },
  );
}

class QueueScreen extends ConsumerWidget {
  const QueueScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(sessionProvider).transport!;
    return Scaffold(
      appBar: AppBar(title: const Text('Play queue')),
      body: t.tracks.isEmpty
          ? empty('Nothing queued yet.')
          : ReorderableListView.builder(
              itemCount: t.tracks.length,
              onReorderItem: (a, b) => t.move(a, b > a ? b + 1 : b),
              itemBuilder: (_, i) => MusicTile(
                t.tracks[i],
                key: ValueKey('$i-${t.tracks[i].id}'),
                tap: () => t.start([...t.tracks], i),
                trailing: action('Remove', Icons.close, () => t.remove(i)),
              ),
            ),
    );
  }
}
