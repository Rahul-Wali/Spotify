import 'dart:async';
import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_android/webview_flutter_android.dart';

import '../../app/theme.dart';
import 'youtube.dart';

const playerOrigin = 'https://$androidPackage';

/// Use the app ID as the WebView referrer. Nothing from catalog titles,
/// account settings or the Data API credential is injected into the page.
String playerDocument(String id) {
  if (!DiscoveryItem.validId(id)) {
    throw const FormatException('Invalid YouTube ID');
  }
  return '''<!DOCTYPE html>
<html><head><meta name="viewport" content="width=device-width,initial-scale=1">
<meta name="referrer" content="strict-origin-when-cross-origin">
<style>html,body,#player{width:100%;height:100%;margin:0;border:0;background:#000;display:block}</style>
</head><body><div id="player"></div>
<script>
let yt, allowed = true;
const report = message => PulseEvents.postMessage(String(message));
function silence(){allowed=false; if(yt && yt.pauseVideo) yt.pauseVideo();}
function playVisible(){if(allowed && !document.hidden && yt && yt.playVideo) yt.playVideo();}
document.addEventListener('visibilitychange',()=>{ if(document.hidden) silence(); });
window.addEventListener('pagehide',silence);
function onYouTubeIframeAPIReady(){
  yt=new YT.Player('player',{
    width:'100%', height:'100%', videoId:${jsonEncode(id)},
    playerVars:{controls:1, playsinline:1, origin:'$playerOrigin', rel:0, fs:1},
    events:{
      onReady:()=>report('ready'),
      onAutoplayBlocked:()=>report('tap'),
      onError:e=>report('error:'+e.data),
      onStateChange:e=>{
        if(e.data===1 && document.hidden){silence();return;}
        report('state:'+e.data);
      }
    }
  });
}
</script><script src="https://www.youtube.com/iframe_api" onerror="report('offline')"></script>
</body></html>''';
}

String playerError(String code) => switch (code) {
  'error:101' ||
  'error:150' => 'The owner disabled embedded playback. Choose another result.',
  'error:100' => 'This video is private or no longer available.',
  'error:153' => 'YouTube could not verify the app identity.',
  'error:152' => 'YouTube could not verify this device.',
  'offline' => 'YouTube did not load. Check your connection and retry.',
  _ => 'This item cannot play here. Try another result.',
};

/// The frame is pinned above the queue. A foreground-only player has no
/// connection to just_audio, downloads or the Android background media service.
class YouTubeFrame extends StatefulWidget {
  final String id;
  final VoidCallback onEnded;
  final VoidCallback onPlaying;
  final OnShowCustomWidgetCallback onShowFullscreen;
  final VoidCallback onHideFullscreen;
  const YouTubeFrame(
    this.id, {
    required this.onEnded,
    required this.onPlaying,
    required this.onShowFullscreen,
    required this.onHideFullscreen,
    super.key,
  });
  @override
  State<YouTubeFrame> createState() => YouTubeFrameState();
}

class YouTubeFrameState extends State<YouTubeFrame>
    with WidgetsBindingObserver {
  WebViewController? web;
  Timer? timeout;
  String status = 'Loading YouTube…';
  String? failure;
  int attempt = 0;
  bool allowStart = true, started = false;
  bool get visible =>
      mounted &&
      WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed &&
      (ModalRoute.of(context)?.isCurrent ?? false);
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _load();
  }

  Future<void> _load() async {
    final stamp = ++attempt;
    timeout?.cancel();
    started = false;
    allowStart = true;
    try {
      final controller = WebViewController();
      final platform = controller.platform;
      if (platform is AndroidWebViewController) {
        await platform.setMediaPlaybackRequiresUserGesture(false);
        // Keep the route current so playback and lifecycle events still reach it.
        await platform.setCustomWidgetCallbacks(
          onShowCustomWidget: (content, close) {
            if (!mounted || stamp != attempt || !visible) {
              close();
              return;
            }
            widget.onShowFullscreen(content, close);
          },
          onHideCustomWidget: () {
            if (mounted && stamp == attempt) widget.onHideFullscreen();
          },
        );
      }
      await controller.setJavaScriptMode(JavaScriptMode.unrestricted);
      await controller.setBackgroundColor(Colors.black);
      await controller.addJavaScriptChannel(
        'PulseEvents',
        onMessageReceived: (message) {
          if (mounted && stamp == attempt) _event(message.message);
        },
      );
      await controller.setNavigationDelegate(
        NavigationDelegate(
          onWebResourceError: (e) {
            if (e.isForMainFrame == true && stamp == attempt && mounted) {
              _event('offline');
            }
          },
        ),
      );
      if (!mounted || stamp != attempt) return;
      setState(() => web = controller);
      timeout = Timer(const Duration(seconds: 25), () {
        if (mounted && attempt == stamp) _event('offline');
      });
      await controller.loadHtmlString(
        playerDocument(widget.id),
        baseUrl: '$playerOrigin/',
      );
    } catch (_) {
      if (mounted && stamp == attempt) _event('offline');
    }
  }

  void _event(String message) {
    if (message.startsWith('error:') || message == 'offline') {
      timeout?.cancel();
      pause();
      widget.onHideFullscreen();
      setState(() => failure = playerError(message));
      return;
    }
    if (failure != null) return;
    if (message == 'ready') {
      timeout?.cancel();
      if (visible && allowStart) unawaited(_script('playVisible()'));
    }
    if (message == 'state:1') {
      timeout?.cancel();
      if (!visible) {
        pause();
        return;
      }
      started = true;
      widget.onPlaying();
    }
    if (message == 'state:0' && started && visible) {
      started = false;
      widget.onEnded();
    }
    final text = switch (message) {
      'state:1' => 'Playing on YouTube',
      'state:0' => 'Ended',
      'state:2' => 'Paused',
      'state:3' => 'Buffering…',
      'tap' || 'ready' || 'state:5' => 'Tap play if needed',
      _ => null,
    };
    if (text != null && mounted) setState(() => status = text);
  }

  Future<void> _script(String code) async {
    try {
      await web?.runJavaScript(code);
    } catch (_) {
      /* View already detached. */
    }
  }

  void pause() {
    allowStart = false;
    unawaited(_script('if(typeof silence==="function")silence()'));
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) pause();
  }

  @override
  void dispose() {
    attempt++;
    timeout?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    pause();
    unawaited(
      _script('if(typeof yt!=="undefined" && yt && yt.destroy)yt.destroy()'),
    );
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (failure != null) {
      return ColoredBox(
        color: panel,
        child: Center(
          child: SingleChildScrollView(
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text(failure!, textAlign: TextAlign.center),
                ),
                OutlinedButton.icon(
                  onPressed: () {
                    setState(() {
                      web = null;
                      failure = null;
                      status = 'Loading YouTube…';
                    });
                    _load();
                  },
                  icon: const Icon(Icons.refresh),
                  label: const Text('Retry'),
                ),
              ],
            ),
          ),
        ),
      );
    }
    if (web == null) return const Center(child: CircularProgressIndicator());
    return Semantics(
      label: status,
      child: WebViewWidget(controller: web!),
    );
  }
}
