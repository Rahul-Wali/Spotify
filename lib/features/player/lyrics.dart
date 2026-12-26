import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../shared/session.dart';
import '../../shared/widgets.dart';
import '../../app/theme.dart';

int lineAt(List<int> times, Duration time) =>
    times.lastIndexWhere((ms) => ms <= time.inMilliseconds);

class Lyrics extends ConsumerStatefulWidget {
  const Lyrics({super.key});
  @override
  ConsumerState<Lyrics> createState() => _LyricsState();
}

class _LyricsState extends ConsumerState<Lyrics> {
  final scroll = ScrollController();
  String previous = '';
  @override
  void dispose() {
    scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext c) {
    final s = ref.watch(sessionProvider), e = s.now;
    final times = e?.lyrics.keys.toList() ?? [];
    times.sort();
    return Scaffold(
      appBar: AppBar(title: Text(e?.title ?? 'Lyrics')),
      body: times.isEmpty
          ? empty('Lyrics are unavailable for this track.')
          : StreamBuilder(
              stream: s.transport!.position,
              builder: (_, v) {
                final current = lineAt(times, v.data ?? Duration.zero);
                final token = '${e!.id}-$current';
                final height = MediaQuery.textScalerOf(c).scale(92);
                if (previous != token) {
                  previous = token;
                  WidgetsBinding.instance.addPostFrameCallback((_) {
                    if (mounted && scroll.hasClients) {
                      scroll.animateTo(
                        (height * (current - 2)).clamp(
                          0.0,
                          scroll.position.maxScrollExtent,
                        ),
                        duration: const Duration(milliseconds: 320),
                        curve: Curves.easeOut,
                      );
                    }
                  });
                }
                return ListView.builder(
                  controller: scroll,
                  itemExtent: height,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 32,
                  ),
                  itemCount: times.length,
                  itemBuilder: (_, i) => InkWell(
                    onTap: () =>
                        s.transport!.seek(Duration(milliseconds: times[i])),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        e.lyrics[times[i]]!,
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.bold,
                          color: i == current ? mint : muted,
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
    );
  }
}
