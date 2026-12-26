import 'package:audio_service/audio_service.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'features/auth/auth.dart';
import 'features/discovery/access.dart';
import 'features/player/handler.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final prefs = await SharedPreferences.getInstance();
  final handler = await AudioService.init(
    builder: PulseHandler.new,
    config: const AudioServiceConfig(
      androidNotificationChannelId: 'com.pulsemusic.app.playback',
      androidNotificationChannelName: 'Playback',
      androidNotificationIcon: 'drawable/notification',
      androidNotificationOngoing: true,
      androidStopForegroundOnPause: true,
    ),
  );
  await handler.initialize();
  await DiscoveryAccess.initialize();
  const url = String.fromEnvironment('SUPABASE_URL');
  const key = String.fromEnvironment('SUPABASE_PUBLISHABLE_KEY');
  final backend = url.isEmpty || key.isEmpty
      ? null
      : await Supabase.initialize(url: url, publishableKey: key);
  runApp(Bootstrap(prefs, handler, backend?.client));
}
