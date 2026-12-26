import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../app/theme.dart';
import '../../shared/widgets.dart';
import 'access.dart';
import 'collection.dart';
import 'youtube.dart';

Future<void> externalLink(BuildContext c, Uri uri) async {
  try {
    if (await launchUrl(uri, mode: LaunchMode.externalApplication)) return;
  } catch (_) {}
  if (c.mounted) {
    ScaffoldMessenger.of(c).showSnackBar(
      const SnackBar(
        content: Text('Could not open the link. Check your browser.'),
      ),
    );
  }
}

class DiscoverySettings extends ConsumerWidget {
  const DiscoverySettings({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final active = ref.watch(discoveryProvider) != null;
    return ListTile(
      leading: const Icon(Icons.travel_explore_rounded, color: mint),
      title: const Text('YouTube discovery'),
      subtitle: Text(
        active
            ? 'Connected on this device'
            : 'Add your own YouTube Data API key',
      ),
      trailing: const Icon(Icons.chevron_right),
      onTap: () async {
        final value = await showDialog<String>(
          context: context,
          builder: (_) => _AccessDialog(active),
        );
        if (value == null || !context.mounted) return;
        try {
          await DiscoveryAccess.configure(value.isEmpty ? null : value);
          if (context.mounted) ref.invalidate(discoveryProvider);
        } catch (_) {
          if (context.mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('Could not update secure storage.')),
            );
          }
        }
      },
    );
  }
}

class _AccessDialog extends StatefulWidget {
  final bool active;
  const _AccessDialog(this.active);
  @override
  State<_AccessDialog> createState() => _AccessState();
}

class _AccessState extends State<_AccessDialog> {
  String value = '';
  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('YouTube discovery'),
    content: SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'YouTube receives chart and online search requests. Your key stays in secure storage on this device across accounts. Videos play in the visible YouTube player in Pulse.',
          ),
          TextButton(
            onPressed: () =>
                externalLink(context, Uri.https('www.youtube.com', '/t/terms')),
            child: const Text('YouTube Terms of Service'),
          ),
          TextButton(
            onPressed: () => externalLink(
              context,
              Uri.https('policies.google.com', '/privacy'),
            ),
            child: const Text('Google Privacy Policy'),
          ),
          TextField(
            obscureText: true,
            enableSuggestions: false,
            autocorrect: false,
            enableIMEPersonalizedLearning: false,
            onChanged: (v) => setState(() => value = v.trim()),
            decoration: InputDecoration(
              labelText: widget.active ? 'Replacement API key' : 'API key',
            ),
          ),
        ],
      ),
    ),
    actions: [
      if (widget.active)
        TextButton(
          onPressed: () => Navigator.pop(context, ''),
          child: const Text('Disconnect'),
        ),
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(
        onPressed: DiscoveryAccess.valid.hasMatch(value)
            ? () => Navigator.pop(context, value)
            : null,
        child: const Text('Save'),
      ),
    ],
  );
}

class DiscoveryCharts extends ConsumerStatefulWidget {
  final Feed initial;
  const DiscoveryCharts({super.key, this.initial = Feed.trending});
  @override
  ConsumerState<DiscoveryCharts> createState() => _ChartState();
}

class _ChartState extends ConsumerState<DiscoveryCharts> {
  late Feed feed = widget.initial;
  @override
  Widget build(BuildContext context) {
    final repo = ref.watch(discoveryProvider);
    if (repo == null) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        heading(
          'YouTube charts',
          action: IconButton(
            tooltip: 'Refresh charts',
            icon: const Icon(Icons.refresh_rounded),
            onPressed: () => setState(() {
              repo.clear();
              version++;
            }),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Wrap(
            spacing: 8,
            children: [
              for (final item in Feed.values)
                ChoiceChip(
                  showCheckmark: false,
                  selected: feed == item,
                  label: Text(['Trending', 'Songs', 'Podcasts'][item.index]),
                  onSelected: (_) => setState(() => feed = item),
                ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 16, 8),
          child: Text(
            feed == Feed.trending
                ? 'Popular music in ${repo.region} · Play in Pulse'
                : 'Most viewed ${feed.name} · uploads from the last 30 days',
            style: const TextStyle(color: muted, fontSize: 13),
          ),
        ),
        OnlineList(repo, feed, '', key: ValueKey(version)),
      ],
    );
  }

  int version = 0;
}

String _views(int? count) {
  if (count == null) return '';
  for (final (unit, mark) in [(1000000000, 'B'), (1000000, 'M'), (1000, 'K')]) {
    if (count >= unit) {
      return ' · ${(count / unit).toStringAsFixed(1)}$mark views';
    }
  }
  return ' · $count views';
}

class OnlineList extends StatefulWidget {
  final YouTubeCatalog catalog;
  final Feed feed;
  final String term;
  final VoidCallback? record;
  const OnlineList(
    this.catalog,
    this.feed,
    this.term, {
    this.record,
    super.key,
  });
  @override
  State<OnlineList> createState() => _OnlineState();
}

class _OnlineState extends State<OnlineList> {
  int limit = 4;
  Future<List<DiscoveryItem>>? job;
  Timer? debounce;
  @override
  void initState() {
    super.initState();
    schedule();
  }

  @override
  void didUpdateWidget(OnlineList old) {
    super.didUpdateWidget(old);
    if (widget.term != old.term ||
        widget.feed != old.feed ||
        widget.catalog != old.catalog) {
      schedule();
    }
  }

  @override
  void dispose() {
    debounce?.cancel();
    super.dispose();
  }

  void schedule() {
    debounce?.cancel();
    job = null;
    limit = widget.term.isEmpty ? 4 : 8;
    if (widget.term.isEmpty) {
      job = widget.catalog.find(widget.feed);
    } else if (widget.term.length >= 2 && !movieQuery(widget.term)) {
      debounce = Timer(const Duration(milliseconds: 800), () {
        if (mounted) {
          final pending = widget.catalog.find(widget.feed, widget.term);
          setState(() {
            job = pending;
          });
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.term.isNotEmpty && widget.term.length < 2) {
      return const SizedBox.shrink();
    }
    return FutureBuilder<List<DiscoveryItem>>(
      future: job,
      builder: (c, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Padding(
            padding: EdgeInsets.all(24),
            child: LinearProgressIndicator(),
          );
        }
        if (snapshot.hasError) {
          final error = snapshot.error;
          return empty(
            error is DiscoveryFailure ? error.message : 'YouTube unavailable.',
            retry: () => setState(schedule),
          );
        }
        final items = snapshot.requireData;
        if (items.isEmpty) {
          return empty(
            'No matching ${widget.feed == Feed.podcasts ? 'podcasts' : 'songs'} on YouTube.',
          );
        }
        return Column(
          children: [
            for (final (index, item) in items.take(limit).indexed)
              ListTile(
                leading: CircleAvatar(
                  radius: 19,
                  backgroundColor: const Color(0xff1c3931),
                  foregroundColor: mint,
                  child: widget.term.isEmpty
                      ? Text('${index + 1}')
                      : Icon(
                          widget.feed == Feed.podcasts
                              ? Icons.podcasts
                              : Icons.music_note_rounded,
                          size: 20,
                        ),
                ),
                title: label(item.title, lines: 2),
                subtitle: label(
                  '${item.channel}${_views(item.views)}',
                  size: 12,
                  color: muted,
                  lines: 2,
                ),
                trailing: const Tooltip(
                  message: 'Play in Pulse',
                  child: Icon(Icons.play_circle_outline, size: 28, color: mint),
                ),
                onLongPress: () => saveOnline(
                  context,
                  ProviderScope.containerOf(
                    context,
                    listen: false,
                  ).read(onlineLibrary),
                  item,
                ),
                onTap: () {
                  widget.record?.call();
                  playOnline(context, items, index);
                },
              ),
            if (items.length > limit)
              TextButton(
                onPressed: () => setState(() => limit += 8),
                child: const Text('Show more'),
              ),
          ],
        );
      },
    );
  }
}
