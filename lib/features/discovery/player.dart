import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../../shared/session.dart';
import '../../shared/widgets.dart';
import 'collection.dart';
import 'frame.dart';

class OnlinePlayer extends ConsumerStatefulWidget {
  final OnlineQueue queue;
  const OnlinePlayer(this.queue, {super.key});
  @override
  ConsumerState<OnlinePlayer> createState() => _PlayerState();
}

class _PlayerState extends ConsumerState<OnlinePlayer> {
  GlobalKey<YouTubeFrameState> frame = GlobalKey();
  OnlineQueue get queue => widget.queue;
  final scroll = ScrollController();
  bool fullscreen = false;
  Widget? nativeVideo;
  VoidCallback? closeNativeVideo;

  void enterFullscreen([Widget? video, VoidCallback? close]) {
    setState(() {
      fullscreen = true;
      nativeVideo = video;
      closeNativeVideo = close;
    });
    SystemChrome.setPreferredOrientations(const [
      DeviceOrientation.landscapeLeft,
      DeviceOrientation.landscapeRight,
    ]);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
  }

  void restoreDisplay() {
    SystemChrome.setPreferredOrientations(const []);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  }

  void exitFullscreen({bool fromWebView = false}) {
    if (!fullscreen) return;
    final close = closeNativeVideo;
    setState(() {
      fullscreen = false;
      nativeVideo = null;
      closeNativeVideo = null;
    });
    if (!fromWebView) close?.call();
    restoreDisplay();
  }

  @override
  void initState() {
    super.initState();
    ref.read(sessionProvider).transport?.pause();
  }

  @override
  void dispose() {
    if (fullscreen) {
      closeNativeVideo?.call();
      restoreDisplay();
    }
    scroll.dispose();
    super.dispose();
  }

  void select(int i) {
    if (!queue.select(i)) return;
    frame.currentState?.pause();
    // The next queue item gets its own iframe in the expanded layout.
    closeNativeVideo?.call();
    setState(() {
      nativeVideo = null;
      closeNativeVideo = null;
      frame = GlobalKey();
    });
    if (scroll.hasClients) scroll.jumpTo(0);
  }

  @override
  Widget build(BuildContext context) {
    final session = ref.read(sessionProvider);
    ref.listen(sessionProvider.select((s) => s.transport?.playing ?? false), (
      _,
      playing,
    ) {
      if (playing) frame.currentState?.pause();
    });
    final library = ref.watch(onlineLibrary);
    final item = queue.current;
    final liked = library.contains(OnlineLibrary.liked, item.id);
    final list = CustomScrollView(
      controller: scroll,
      slivers: [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 18, 18, 4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                label(item.title, size: 19, lines: 3),
                const SizedBox(height: 6),
                label(item.channel, size: 14, color: muted, lines: 2),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 4,
                  children: [
                    IconButton(
                      tooltip: 'Previous',
                      onPressed: queue.index == 0
                          ? null
                          : () => select(queue.index - 1),
                      icon: const Icon(Icons.skip_previous_rounded),
                    ),
                    IconButton(
                      tooltip: 'Next',
                      onPressed: queue.index + 1 == queue.items.length
                          ? null
                          : () => select(queue.index + 1),
                      icon: const Icon(Icons.skip_next_rounded),
                    ),
                    IconButton(
                      tooltip: liked ? 'Remove favourite' : 'Add favourite',
                      color: liked ? mint : null,
                      icon: Icon(
                        liked ? Icons.favorite : Icons.favorite_outline,
                      ),
                      onPressed: () =>
                          library.toggle(OnlineLibrary.liked, item.id),
                    ),
                    IconButton(
                      tooltip: 'Save to playlist',
                      icon: const Icon(Icons.playlist_add_rounded),
                      onPressed: () {
                        frame.currentState?.pause();
                        saveOnline(context, library, item);
                      },
                    ),
                  ],
                ),
                const Divider(),
                const SizedBox(height: 8),
                label(
                  'Queue · ${queue.index + 1} of ${queue.items.length}',
                  size: 17,
                ),
                const SizedBox(height: 8),
              ],
            ),
          ),
        ),
        SliverReorderableList(
          itemCount: queue.items.length,
          onReorderItem: (from, to) => setState(() => queue.move(from, to)),
          itemBuilder: (c, i) {
            final entry = queue.items[i], selected = i == queue.index;
            return Material(
              key: ValueKey(entry.id),
              color: selected ? const Color(0xff182d24) : Colors.transparent,
              child: ListTile(
                leading: ReorderableDragStartListener(
                  index: i,
                  child: const Icon(Icons.drag_handle, color: muted),
                ),
                title: label(
                  entry.title,
                  lines: 2,
                  color: selected ? mint : Colors.white,
                ),
                subtitle: label(entry.channel, size: 12, color: muted),
                onTap: selected ? null : () => select(i),
                trailing: selected
                    ? const Icon(Icons.graphic_eq, color: mint)
                    : action(
                        'Remove from queue',
                        Icons.close,
                        () => setState(() => queue.remove(i)),
                      ),
              ),
            );
          },
        ),
      ],
    );
    final view = YouTubeFrame(
      item.id,
      key: frame,
      onEnded: () {
        if (session.autoplay) select(queue.index + 1);
      },
      onPlaying: () => session.transport?.pause(),
      onShowFullscreen: enterFullscreen,
      onHideFullscreen: () => exitFullscreen(fromWebView: true),
    );
    return PopScope(
      canPop: !fullscreen,
      onPopInvokedWithResult: (popped, _) {
        if (popped) {
          frame.currentState?.pause();
        } else if (fullscreen) {
          exitFullscreen();
        }
      },
      child: Scaffold(
        resizeToAvoidBottomInset: false,
        backgroundColor: fullscreen ? Colors.black : ink,
        appBar: fullscreen
            ? null
            : AppBar(
                title: const Text('YouTube', style: TextStyle(fontSize: 18)),
                centerTitle: true,
                actions: [
                  IconButton(
                    tooltip: 'Full screen',
                    icon: const Icon(Icons.fullscreen_rounded),
                    onPressed: enterFullscreen,
                  ),
                ],
              ),
        body: SafeArea(
          child: LayoutBuilder(
            builder: (c, box) {
              final w = box.maxWidth, h = box.maxHeight;
              if (h < 200 || w < 200) {
                return empty('Expand the window to play YouTube here.');
              }
              final sideBySide = w > 540 && h < 430;
              final height = math.max(200.0, math.min(w * 9 / 16, h * .52));
              // Resize the existing platform view in place across rotation.
              return Stack(
                fit: StackFit.expand,
                children: [
                  Flex(
                    direction: sideBySide ? Axis.horizontal : Axis.vertical,
                    children: [
                      SizedBox(
                        width: fullscreen || !sideBySide ? w : w * .58,
                        height: fullscreen || sideBySide ? h : height,
                        child: view,
                      ),
                      if (!fullscreen) Expanded(child: list),
                    ],
                  ),
                  if (nativeVideo != null)
                    ColoredBox(color: Colors.black, child: nativeVideo),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}
