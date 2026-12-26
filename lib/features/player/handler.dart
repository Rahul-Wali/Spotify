import 'dart:async';
import 'dart:io';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:audio_service/audio_service.dart';
import 'package:audio_session/audio_session.dart';
import 'package:just_audio/just_audio.dart';
import 'package:path_provider/path_provider.dart';

import '../catalog/domain/catalog.dart';
import '../../shared/session.dart';
import 'order.dart';

/// One native player. The media session and Flutter controls use the same order.
class PulseHandler extends BaseAudioHandler implements Transport {
  final player = AudioPlayer();
  final order = PlayOrder();
  final List<StreamSubscription<dynamic>> subscriptions = [];
  Session? session;
  int generation = 0;
  bool busy = false, finished = false, playWhenReady = false;
  @override
  String output = 'Android audio output';
  DateTime lastSave = DateTime.now();
  @override
  List<Entry> get tracks => order.items;
  @override
  int get current => order.index;
  @override
  bool get playing => !busy && player.playing && !finished;
  bool get _playRequested => busy ? playWhenReady : playing;
  @override
  bool get shuffled => order.shuffled;
  @override
  int get loop => order.loop;
  @override
  Stream<Duration> get position => player.positionStream;
  Future<void> initialize() async {
    final focus = await AudioSession.instance;
    await focus.configure(const AudioSessionConfiguration.music());
    subscriptions.add(focus.becomingNoisyEventStream.listen((_) => pause()));
    subscriptions.add(
      focus.devicesStream.listen((devices) {
        // audio_session still marks Android device classification experimental.
        final names = devices
            .where(
              (d) =>
                  d.isOutput &&
                  [
                    // ignore: experimental_member_use
                    AudioDeviceType.bluetoothA2dp,
                    // ignore: experimental_member_use
                    AudioDeviceType.wiredHeadphones,
                    // ignore: experimental_member_use
                    AudioDeviceType.wiredHeadset,
                  ].contains(d.type),
            )
            .map((d) => d.name);
        output = names.isEmpty
            ? 'Android audio output'
            : 'Connected · ${names.first}';
        session?.changed();
      }),
    );
    subscriptions.add(
      player.playbackEventStream.listen(
        (event) {
          if (event.processingState == ProcessingState.completed &&
              !busy &&
              !finished &&
              player.playing) {
            finished = true;
            final stamp = generation;
            // just_audio dispatches synchronously. Pause and replace the source
            // after the completion event has finished notifying all listeners.
            scheduleMicrotask(() async {
              if (stamp != generation || !finished || !player.playing) return;
              final next = session?.autoplay == false && loop == 0
                  ? null
                  : order.step(1, automatic: true);
              if (next != null) {
                await load(true);
              } else {
                await pause();
              }
            });
            return;
          }
          broadcast();
        },
        onError: (Object e) {
          final stamp = generation;
          scheduleMicrotask(() {
            if (stamp == generation) failure();
          });
        },
      ),
    );
    subscriptions.add(
      player.playingStream.listen((_) {
        broadcast();
        session?.changed();
      }),
    );
    subscriptions.add(
      player.positionStream.listen((_) {
        if (DateTime.now().difference(lastSave).inSeconds >= 5) {
          save();
          lastSave = DateTime.now();
        }
      }),
    );
  }

  void failure() {
    busy = false;
    pause();
    session?.message(
      'Unable to play this song. Check the connection or try another track.',
    );
  }

  void broadcast() {
    playbackState.add(
      PlaybackState(
        controls: [
          MediaControl.skipToPrevious,
          _playRequested ? MediaControl.pause : MediaControl.play,
          MediaControl.skipToNext,
          MediaControl.stop,
        ],
        systemActions: const {MediaAction.seek},
        androidCompactActionIndices: const [0, 1, 2],
        processingState: busy
            ? AudioProcessingState.loading
            : AudioProcessingState.values[player.processingState.index],
        playing: _playRequested,
        updatePosition: player.position,
        bufferedPosition: player.bufferedPosition,
        speed: player.speed,
        queueIndex: current < 0 ? null : current,
        shuffleMode: shuffled
            ? AudioServiceShuffleMode.all
            : AudioServiceShuffleMode.none,
        repeatMode: AudioServiceRepeatMode.values[loop],
      ),
    );
  }

  MediaItem metadata(Entry e) => MediaItem(
    id: e.id,
    title: e.title,
    artist: e.subtitle,
    duration: Duration(seconds: e.duration),
    artUri: e.art.startsWith('https://') ? Uri.tryParse(e.art) : null,
  );
  void sync() {
    queue.add(tracks.map(metadata).toList());
    broadcast();
    session?.changed();
    save();
  }

  void save() {
    final s = session;
    if (s == null) return;
    s.prefs?.setString(
      'queue-${s.scope}',
      jsonEncode({
        'tracks': tracks.map((e) => e.toJson()).toList(),
        'index': current,
        'position': busy || finished ? 0 : player.position.inMilliseconds,
        'loop': loop,
        'shuffle': shuffled,
      }),
    );
  }

  Future<void> attach(Session s) async {
    if (session != null) {
      save();
      session = null;
      await stop();
    }
    session = s;
    s.transport = this;
    final raw = s.prefs?.getString('queue-${s.scope}');
    if (raw == null) return;
    try {
      final data = jsonDecode(raw);
      order.reset(
        (data['tracks'] as List).map((e) => Entry.fromJson(e)).toList(),
        data['index'],
      );
      order.loop = data['loop'];
      order.shuffled = data['shuffle'];
      order.rebuild();
      s.remember(tracks);
      if (current >= 0) {
        await load(false, Duration(milliseconds: data['position']));
      }
    } catch (_) {
      order.reset([], 0);
    }
  }

  @override
  void start(List<Entry> entries, int index, {bool shuffle = false}) {
    if (entries.isEmpty) return;
    order.reset(entries, index, shuffle: shuffle);
    load(true);
  }

  Future<void> load(bool autoplay, [Duration offset = Duration.zero]) async {
    final stamp = ++generation;
    if (current < 0) return;
    final e = tracks[current];
    if (e.duration > 0 && offset.inSeconds >= e.duration) {
      offset = Duration.zero;
    }
    playWhenReady = autoplay;
    busy = true;
    finished = false;
    mediaItem.add(metadata(e));
    sync();
    try {
      await player.pause();
      if (stamp != generation) return;
      final file = session?.offline[e.id];
      final path = file != null && File(file).existsSync()
          ? file
          : session?.quality == 'Data saver' && e.low.isNotEmpty
          ? e.low
          : e.audio;
      if (e.art.startsWith('assets/images/')) {
        final cover = File(
          '${(await getTemporaryDirectory()).path}/${e.art.split('/').last}',
        );
        if (!await cover.exists()) {
          await cover.writeAsBytes(
            (await rootBundle.load(e.art)).buffer.asUint8List(),
          );
        }
        if (stamp != generation) return;
        mediaItem.add(metadata(e).copyWith(artUri: cover.uri));
      }
      if (stamp != generation) return;
      final source = path.startsWith('assets/demo_audio/')
          ? AudioSource.asset(path)
          : path == file
          ? AudioSource.file(path)
          : path.startsWith('https://')
          ? AudioSource.uri(Uri.parse(path))
          : throw const FormatException();
      await player.setAudioSource(source, initialPosition: offset);
      if (stamp != generation) return;
      busy = false;
      if (playWhenReady) {
        session?.played(e);
        unawaited(play());
      }
      broadcast();
      session?.changed();
    } catch (_) {
      if (stamp == generation) failure();
    }
  }

  @override
  Future<void> play() async {
    if (current < 0) return;
    if (busy) {
      playWhenReady = true;
      broadcast();
      return;
    }
    if (finished) {
      finished = false;
      await player.seek(Duration.zero);
    }
    try {
      await player.play();
    } catch (_) {
      failure();
    }
  }

  @override
  Future<void> pause() async {
    playWhenReady = false;
    await player.pause();
    broadcast();
    save();
    session?.changed();
  }

  @override
  void toggle() => _playRequested ? pause() : play();
  @override
  Future<void> seek(Duration position) async {
    finished = false;
    await player.seek(position);
    broadcast();
  }

  @override
  Future<void> skipToNext() async {
    if (order.step(1) != null) {
      await load(true);
    } else {
      await pause();
      await seek(Duration.zero);
    }
  }

  @override
  Future<void> skipToPrevious() async {
    if (player.position.inSeconds > 3) {
      await seek(Duration.zero);
    } else if (order.step(-1) != null) {
      await load(true);
    }
  }

  @override
  Future<void> skipToQueueItem(int index) async {
    if (index >= 0 && index < tracks.length) {
      order.index = index;
      await load(true);
    }
  }

  @override
  void next() => skipToNext();
  @override
  void previous() => skipToPrevious();
  @override
  void mix() {
    order.shuffled = !shuffled;
    order.rebuild();
    sync();
  }

  @override
  void repeat() {
    order.loop = (loop + 1) % 3;
    sync();
  }

  @override
  void append(Entry song) {
    if (tracks.isEmpty) {
      order.reset([song], 0);
      load(false);
    } else {
      tracks.add(song);
      order.order.add(tracks.length - 1);
      sync();
    }
  }

  @override
  void remove(int index) {
    final active = order.delete(index);
    if (tracks.isEmpty) {
      stop();
    } else if (active) {
      load(_playRequested);
    } else {
      sync();
    }
  }

  @override
  void move(int from, int to) {
    order.reorder(from, to);
    sync();
  }

  @override
  Future<void> stop() async {
    generation++;
    busy = false;
    finished = false;
    order.reset([], 0);
    await player.stop();
    mediaItem.add(null);
    sync();
    await super.stop();
  }

  @override
  Future<void> onTaskRemoved() async {
    if (!_playRequested) await stop();
  }

  Future<void> close() async {
    save();
    for (final sub in subscriptions) {
      await sub.cancel();
    }
    await player.dispose();
  }
}
